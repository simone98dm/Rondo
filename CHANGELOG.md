# Changelog

All notable changes to Rondo are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Disk analysis and cleaning powered by [Mole](https://github.com/tw93/mole) (`brew install mole`).
- Disk Clean **Overview**: free space, a donut of the home folder, heavy locations, and an explorer with a treemap or tree list view.
- Disk Clean **Clean** and **Optimize** modes, each showing Mole's dry run before you confirm.
- Welcome wizard on first launch: what Rondo does, the permissions each feature needs, and where to find it. Open it again from Settings → General.

### Changed

- The Disk Clean window uses Mole for every scan and cleanup.
- The popover has three tabs, Now, Windows and Files, and its height follows the content.
- Click a zone in the Windows tab to move the window that was in front.
- The Now tab shows the local IP address under Network.
- Top apps can be sorted by memory or CPU, and Stay awake has its duration next to it.
- The file wheels have larger text, show the file, the current choice and the three keys, and stay on screen near the edges.
- Window Ring shows its outer zones as a second band.
- Settings has five sections instead of nine. Setup lists every permission and helper app and counts what's missing.

### Removed

- The Disk and Switcher tabs: use the Disk ring and Settings → Windows.
- The wheel opacity setting.
- The built-in disk scanner and cleaner, with its custom targets. Their saved settings are removed on launch.

### Fixed

- Asking for a permission now shows the macOS prompt, so Rondo appears in the System Settings list.
- ⌘, opened an empty Settings window.
- The highlight of the selected tab or quick toggle didn't fill the whole button.

### Security

- Release builds use the hardened runtime and no debug entitlement, so other programs can't load code into Rondo and use its permissions.
- Files extracted or repacked from a downloaded archive stay marked as downloaded, so Gatekeeper still checks them, even if the archive locks them.
- EPUB, PPTX, XLSX and ODS files can't pull other files from your Mac into the converted copy.
- File names starting with `-` or `@` are no longer read as options by `zip` and `tar`, and Zip keeps links as links.
- Mole starts with a clean environment and finds system tools before Homebrew's.
- Remove Metadata drops data tracks from videos, and redacted photos lose their location and other metadata.
- The photo editor says when an edit also applies to other selected images, and that pixelated or blurred text can be recovered.
- SVGs that link to other files are refused, and `javascript:` links are dropped from converted documents.
- Remove Metadata also clears XMP from PDFs and cover pictures from audio files. Subtitles in videos are kept.
- Edit Metadata on several files only changes the fields you fill in. Before, it copied the first file's values to all of them.
- CSV and TSV exports keep text that looks like a formula as text, and Copy Path quotes names with line breaks.
- Zip marks the archive as downloaded when it contains downloaded files.
- Extraction stops when less than 1 GB of disk space is left, and images over 500 megapixels are refused.
- Long PDFs, large photos and damaged media no longer freeze the editors while they open.
- Malformed subtitles, spreadsheets, presentations, PDFs and file names no longer crash Rondo.

## [1.0.0] - 2026-10-25

First public release.

[Unreleased]: https://github.com/simone98dm/Rondo/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/simone98dm/Rondo/releases/tag/v1.0.0
