import AppKit
import SwiftUI

struct TutorialView: View {
    /// TUTORIAL.md lives in each .lproj folder, so Bundle picks the file for the interface language.
    private var blocks: [String] {
        guard let url = Bundle.main.url(forResource: "TUTORIAL", withExtension: "md"),
              let guide = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return guide.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let sections = blocks
                if sections.isEmpty {
                    Text("The tutorial file couldn’t be opened. Open docs/TUTORIAL.md in the Sippy project.")
                }
                ForEach(Array(sections.enumerated()), id: \.offset) { _, block in
                    section(block)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 520, minHeight: 400)
        .background(.background)
    }

    @ViewBuilder private func section(_ block: String) -> some View {
        if let illustration = illustration(from: block) {
            Image(nsImage: illustration.image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
                .padding(.vertical, 6)
                .accessibilityLabel(illustration.label)
        } else if block.hasPrefix("# ") {
            Text(block.dropFirst(2)).font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
        } else if block.hasPrefix("## ") {
            Text(block.dropFirst(3)).font(.title2.weight(.semibold))
                .padding(.top, 18).accessibilityAddTraits(.isHeader)
        } else if block.hasPrefix("### ") {
            Text(block.dropFirst(4)).font(.headline)
                .padding(.top, 6).accessibilityAddTraits(.isHeader)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(block.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                    Text(.init(String(line)))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Accepts only `![label](tutorial-images/…/name.png|jpg)` and loads the file from the app bundle.
    private func illustration(from block: String) -> (image: NSImage, label: String)? {
        guard block.hasPrefix("!["), block.hasSuffix(")"), !block.contains("\n"),
              let divider = block.range(of: "](") else { return nil }
        let path = String(block[divider.upperBound..<block.index(before: block.endIndex)])
        var components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard components.count >= 2, components.first == "tutorial-images",
              !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else { return nil }
        let file = components.removeLast()
        guard let extensionStart = file.lastIndex(of: ".") else { return nil }
        let name = String(file[..<extensionStart])
        let type = String(file[file.index(after: extensionStart)...])
        guard !name.isEmpty, ["jpg", "png"].contains(type),
              let url = Bundle.main.url(forResource: name, withExtension: type, subdirectory: components.joined(separator: "/")),
              let image = NSImage(contentsOf: url) else { return nil }
        let label = block[block.index(block.startIndex, offsetBy: 2)..<divider.lowerBound]
        return (image, String(label))
    }
}
