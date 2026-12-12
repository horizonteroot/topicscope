# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
