# Security

## Reporting a problem

Please report security issues privately through GitHub's **Report a vulnerability** button on the repository's Security tab, not in a public issue. Include what you found, how to reproduce it, and which Sippy version you used.

## What Sippy does and doesn't do

- Release builds are **not signed with a Developer ID or notarized** by Apple. macOS will ask you to approve the app the first time (see the README). Only download Sippy from https://sippy.pages.dev or this repository's releases.
- The optional Wine download is checked against SHA-256 values pinned in the source before it is extracted. That proves the file is the expected one; it doesn't make Wine or Windows programs safe.
- Windows programs run under Wine with your macOS user's permissions. Wine isn't a sandbox. A Windows program in a bottle can read and write files your account can reach. Only run installers you trust.
- Sippy passes Wine a small set of environment variables (user, locale, display, path), so tokens and API keys in your shell environment aren't handed to Windows programs.
- Sippy doesn't change Gatekeeper, quarantine or other macOS security settings.
- Log files can contain account names or session details from Windows apps. Review them before sharing.
