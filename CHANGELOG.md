# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2027-01-01

### Added

- Silero, RHVoice and Piper voices can be downloaded for reading aloud
- Ten offline voices can be downloaded for reading aloud
- Several book files are added at once, with the progress and a summary
- A book is pinned and unpinned from its right-click menu

### Changed

- All actions of the selected text open with one button, reading aloud can be stopped without a selection
- The empty library has one clear button, a clean import ends with a short message
- The voices for reading aloud are listed from the best to the worst
- The project is under Apache 2.0 or GPL 3.0, a build to share has no code of Silero
- Reading aloud is among the first actions of the selected text
- Widget tests of the reader do not hide overflow errors

### Fixed

- The pause between sentences is the same for every downloaded voice, old sound files are removed
- The system voice speaks on Android 11 and newer, a missing voice is reported, screen readers find the buttons of the voices
- A big library is sorted by author many times faster
- The chapter images test does not depend on the tests run before it
- A question of a test inside a book keeps its question mark
- Reading aloud at 2.5 and 3 is faster than at 2 on Android
- The reading week keeps its first day when the clock changes
- The command palette is driven by the arrow keys and opens once
- The menu offers speech synchronised with the text only when the chapter has it
- Leaving the results of a test inside a book does not close the book
- A name hidden behind underscores does not break the book in the scroll mode
- Long words stay whole with a large print on every screen, the empty collections fit
- ShellCheck knows the directive of its settings
- The dump of database schema 20 is in the repository
- The screens fit a narrow phone with a large print, buttons and names are not broken inside words
- The button of reading aloud changes when the speech ends by itself

[Unreleased]: https://github.com/Gosayram/glibusta/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/Gosayram/glibusta/releases/tag/v0.2.0

