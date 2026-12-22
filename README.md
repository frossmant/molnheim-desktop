# Molnheim Desktop

Molnheim Desktop is a native macOS app for managing KVM virtual machines through Molnheim. Linux and Windows versions are planned.

> [!IMPORTANT]
> To manage live virtual machines, you need a running [Molnheim server](https://github.com/frossmant/molnheim) connected to a KVM host. Follow the [server setup guide](https://github.com/frossmant/molnheim#getting-started) to get started. The offline demo works without a server.

## Quick start

1. On macOS 14 or later, open `Molnheim.xcodeproj` in Xcode.
2. Select the **MolnheimMac** scheme and **My Mac**, then press **⌘R**.
3. Choose **Explore offline demo** to try five sample machines, or enter your Molnheim server’s HTTPS address (including any deployment subpath) in the **WebVirtCloud server** field.

## Development

After adding source files or editing `project.yml`, run `xcodegen generate`.

Run the offline client checks from the repository root.

```sh
mkdir -p .build
swiftc Core/Client.swift Tests/Checks.swift -o .build/checks && .build/checks
```

[Changelog](CHANGELOG.md) · [Proprietary license](LICENSE.md) · [Server integration](WEBVIRTCLOUD-HANDOFF.md)
