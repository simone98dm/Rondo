# Changelog

All notable changes to Rondo are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Disk analysis and cleaning powered by [Mole](https://github.com/tw93/mole) (`brew install mole`). On first launch without Mole, Rondo opens Disk Clean with the install command to copy.
- Disk Clean **Overview**: free space, a donut of the home folder, heavy locations, and an explorer with a treemap or tree list view.
- Disk Clean **Clean** and **Optimize** modes, each showing Mole's dry run before you confirm.

### Changed

- The Disk Clean window uses Mole for every scan and cleanup.
- The popover has three tabs, Now, Windows and Files, and its height follows the content.
- Click a zone in the Windows tab to move the window that was in front.
- Top apps can be sorted by memory or CPU, and Stay awake has its duration next to it.
- The file wheels have larger text, show the file, the current choice and the three keys, and stay on screen near the edges.
- Window Ring shows its outer zones as a second band.
- Settings has five sections instead of nine. Setup lists every permission and helper app and counts what's missing.

### Removed

- The Disk and Switcher tabs: use the Disk ring and Settings → Windows.
- The wheel opacity setting.
- The built-in disk scanner and cleaner, with its custom targets. Their saved settings are removed on launch.

### Fixed

- ⌘, opened an empty Settings window.
- The highlight of the selected tab or quick toggle didn't fill the whole button.

## [1.0.0] - 2026-10-25

First public release.

[Unreleased]: https://github.com/simone98dm/Rondo/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/simone98dm/Rondo/releases/tag/v1.0.0
