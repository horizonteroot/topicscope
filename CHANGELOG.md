# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Live feed: every message as it arrives, newest first.
- Sparklines next to numeric topics in the tree and next to the numeric
  fields of a JSON payload.
- Message rate meter in the command bar.
- Built-in demo with made-up topics that needs no broker
  (**Explore the demo**, or `--demo`).
- Syntax colouring for JSON values, and values coloured by type in the tree.
- Development options `--demo`, `--feed`, `--tab`, `--light` and `--dark`.

### Changed

- New interface: a command bar instead of the toolbar, a welcome screen
  instead of the connection sheet, an inspector with tabs (value, history,
  publish) that shows numeric values in large type with trend, chart and
  lowest / average / highest, and a deck of chart cards below the topics.
- View settings moved to a popover in the command bar.
- The window has no title bar, and its default size is larger.

## [0.1.0] - 2026-12-12

### Added

- Connection profiles with MQTT over TCP, TLS, WebSocket and secure WebSocket,
  user name and password, custom client ID, custom subscriptions and
  CA / client certificates (PEM or DER).
- Automatic reconnection with back-off.
- Live topic tree with topic and message counters, activity highlighting,
  auto-expand levels, four sort orders, search by topic or value and keyboard
  navigation.
- Sidebar with the topic path, the current value (auto, string, JSON, hex or
  Sparkplug B), a line diff against any earlier message, the message history,
  a publish form with history, and per-topic statistics.
- Chart panel for numeric topics and for numeric fields of JSON payloads.
- Deleting retained topics, one at a time or a whole branch.
- Pausing and resuming updates without losing messages.
- Broker statistics from `$SYS` topics.
- Dark and light appearance, adjustable text size.
