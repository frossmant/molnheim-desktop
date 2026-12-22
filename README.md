# Molnheim Desktop

Molnheim Desktop is a native macOS app for managing KVM virtual machines through WebVirtCloud. Linux and Windows versions are planned.

## Quick start

1. On macOS 14 or later, open `Molnheim.xcodeproj` in Xcode.
2. Select the **MolnheimMac** scheme and **My Mac**, then press **⌘R**.
3. Choose **Explore offline demo** to try five sample machines, or enter your WebVirtCloud HTTPS address, including any deployment subpath.

## Development

After adding source files or editing `project.yml`, run `xcodegen generate`.

Run the offline client checks from the repository root.

```sh
mkdir -p .build
swiftc Core/Client.swift Tests/Checks.swift -o .build/checks && .build/checks
```

[Changelog](CHANGELOG.md) · [Proprietary license](LICENSE.md) · [Server integration](WEBVIRTCLOUD-HANDOFF.md)
