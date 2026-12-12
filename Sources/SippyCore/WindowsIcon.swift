import Foundation

/// Reads the icon a Windows program carries in its own resources, so Sippy can show the real
/// icon of an installed store or program without shipping anyone's logo.
public enum WindowsIcon {
    static let groupIconType: UInt32 = 14
    static let iconType: UInt32 = 3
    /// Executables larger than this are not read (store launchers are well below it).
    static let maximumFileSize = 512 * 1024 * 1024

    /// The program's main icon as the bytes of an .ico file, or nil if it has none or the file
    /// isn't a well-formed Windows executable. Never throws and never reads outside the file.
    public static func icoData(fromExecutable url: URL) -> Data? {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              size > 64, size <= maximumFileSize,
              let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        return icoData(fromPE: data)
    }

    public static func icoData(fromPE data: Data) -> Data? {
        let file = Reader(data)
        guard file.u16(0) == 0x5A4D, let peOffset = file.u32(0x3C).map(Int.init),
              file.u32(peOffset) == 0x0000_4550,
              let sectionCount = file.u16(peOffset + 6).map(Int.init),
              let optionalSize = file.u16(peOffset + 20).map(Int.init) else { return nil }
        let optional = peOffset + 24
        let directories: Int
        switch file.u16(optional) {
        case 0x10B: directories = optional + 96
        case 0x20B: directories = optional + 112
        default: return nil
        }
        // The resource table is data directory 2.
        guard let resourceRVA = file.u32(directories + 2 * 8), resourceRVA != 0,
              optional + optionalSize <= data.count else { return nil }

        var sections: [(virtualAddress: UInt32, virtualSize: UInt32, rawSize: UInt32, rawOffset: UInt32)] = []
        for index in 0..<min(sectionCount, 96) {
            let header = optional + optionalSize + index * 40
            guard let virtualSize = file.u32(header + 8), let virtualAddress = file.u32(header + 12),
                  let rawSize = file.u32(header + 16), let rawOffset = file.u32(header + 20) else { return nil }
            sections.append((virtualAddress, virtualSize, rawSize, rawOffset))
        }
        func offset(ofRVA rva: UInt32, length: Int) -> Int? {
            for section in sections {
                let span = UInt64(max(section.virtualSize, section.rawSize))
                guard UInt64(rva) >= UInt64(section.virtualAddress),
                      UInt64(rva) + UInt64(length) <= UInt64(section.virtualAddress) + span else { continue }
                let position = UInt64(section.rawOffset) + UInt64(rva - section.virtualAddress)
                guard position + UInt64(length) <= UInt64(data.count) else { return nil }
                return Int(position)
            }
            return nil
        }
        guard let root = offset(ofRVA: resourceRVA, length: 16) else { return nil }

        // Resource tree: type → name/ID → language → data entry. Offsets are relative to `root`.
        func entries(_ directory: Int) -> [(id: UInt32, isNamed: Bool, target: Int, isDirectory: Bool)] {
            guard let named = file.u16(directory + 12), let numbered = file.u16(directory + 14) else { return [] }
            var result: [(UInt32, Bool, Int, Bool)] = []
            for index in 0..<min(Int(named) + Int(numbered), 4096) {
                guard let name = file.u32(directory + 16 + index * 8),
                      let target = file.u32(directory + 16 + index * 8 + 4) else { break }
                result.append((name & 0x7FFF_FFFF, name & 0x8000_0000 != 0,
                               root + Int(target & 0x7FFF_FFFF), target & 0x8000_0000 != 0))
            }
            return result
        }
        func resource(_ entry: (id: UInt32, isNamed: Bool, target: Int, isDirectory: Bool)) -> Data? {
            // Follow the first language of this resource to its data entry.
            var node = entry
            for _ in 0..<2 where node.isDirectory {
                guard let first = entries(node.target).first else { return nil }
                node = first
            }
            guard !node.isDirectory, let rva = file.u32(node.target), let size = file.u32(node.target + 4),
                  size > 0, size <= 16 * 1024 * 1024,
                  let start = offset(ofRVA: rva, length: Int(size)) else { return nil }
            return data.subdata(in: data.startIndex + start ..< data.startIndex + start + Int(size))
        }
        let types = entries(root)
        guard let groupType = types.first(where: { !$0.isNamed && $0.id == groupIconType && $0.isDirectory }),
              let iconTypeEntry = types.first(where: { !$0.isNamed && $0.id == iconType && $0.isDirectory }) else { return nil }
        let icons = entries(iconTypeEntry.target).filter { !$0.isNamed }
        // The first group is the one Windows Explorer shows for the program.
        guard let group = entries(groupType.target).first, let directory = resource(group) else { return nil }
        let groupReader = Reader(directory)
        guard groupReader.u16(0) == 0, groupReader.u16(2) == 1,
              let count = groupReader.u16(4).map(Int.init), count > 0, count <= 64 else { return nil }

        var images: [(header: Data, body: Data)] = []
        for index in 0..<count {
            let entry = 6 + index * 14
            guard entry + 14 <= directory.count, let id = groupReader.u16(entry + 12),
                  let icon = icons.first(where: { $0.id == UInt32(id) }), let body = resource(icon) else { continue }
            var header = directory.subdata(in: directory.startIndex + entry ..< directory.startIndex + entry + 8)
            header.appendLittleEndian(UInt32(body.count))
            images.append((header, body))
        }
        guard !images.isEmpty else { return nil }
        var ico = Data()
        ico.appendLittleEndian(UInt16(0)); ico.appendLittleEndian(UInt16(1)); ico.appendLittleEndian(UInt16(images.count))
        var position = 6 + 16 * images.count
        for image in images {
            ico.append(image.header)
            ico.appendLittleEndian(UInt32(position))
            position += image.body.count
        }
        for image in images { ico.append(image.body) }
        return ico
    }

    /// Little-endian reads that return nil instead of reading past the end.
    struct Reader {
        let data: Data
        init(_ data: Data) { self.data = data }
        func u16(_ offset: Int) -> UInt16? {
            guard offset >= 0, offset + 2 <= data.count else { return nil }
            let base = data.startIndex + offset
            return UInt16(data[base]) | UInt16(data[base + 1]) << 8
        }
        func u32(_ offset: Int) -> UInt32? {
            guard let low = u16(offset), let high = u16(offset + 2) else { return nil }
            return UInt32(low) | UInt32(high) << 16
        }
    }
}

extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
