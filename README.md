<p align="center">
  <img src="images/banner.png" alt="TopicScope" width="100%">
</p>

# TopicScope

A native macOS client for exploring MQTT brokers: a live topic tree with a
sparkline on every numeric topic, a live feed of messages, an inspector with
diff and history, a deck of charts and a publish form.

TopicScope is written in Swift and SwiftUI. It ships as a single small binary
with no embedded browser engine or JavaScript runtime.

![TopicScope showing a topic tree, a numeric topic and three charts](docs/screenshot.png)

| Live feed and JSON fields, light appearance |
| --- |
| ![The live feed next to a JSON payload and its numeric fields](docs/screenshot-feed.png) |

Both pictures show the built-in demo, a made-up home that needs no broker:
pick **Explore the demo** on the welcome screen.

## Features

**Connections**

- A welcome screen with the saved connection profiles; connect with one click.
- A built-in demo with made-up topics, to try the app without a broker.
- MQTT 3.1.1 over TCP, TLS, WebSocket and secure WebSocket.
- User name and password, custom client ID, custom subscriptions with QoS.
- CA certificate, client certificate and client key (PEM or DER); certificate
  validation can be switched off for self-signed brokers.
- Automatic reconnection with back-off.

**Topic tree**

- Topics arranged as a hierarchy, with the number of topics below each branch
  and the latest value next to each topic, coloured by type (number, text,
  boolean, JSON, binary).
- A sparkline of the recent values next to every numeric topic.
- Activity highlighting for topics that just received a message.
- Auto-expand levels (collapsed, few, some, most, all) and four sort orders.
- Search by topic name or by value.
- Keyboard navigation with the arrow keys.
- Pause and resume: messages received while paused are applied on resume.

**Live feed**

- Every message as it arrives, newest first; click one to inspect its topic.
- The command bar shows the message rate over the last half minute.

**Inspector**

- Topic path with one-click navigation to any parent level.
- Numeric topics show the value in large type with its trend, a chart and the
  lowest, average and highest value.
- Current value shown as text, highlighted JSON, hex or decoded Sparkplug B.
- The numeric fields of a JSON payload are listed with their own sparkline and
  can be pinned as charts.
- Line diff between the current message and the previous one, or any message
  picked from the history.
- Message history per topic (last 100 messages) with a chart for numeric topics.
- Publish form with QoS, retain flag, JSON formatting and a list of recently
  published messages.
- Message and subtopic counters.
- Delete a retained topic, or a whole branch of retained topics.

**Charts**

- Pin any numeric topic, or any numeric field of a JSON payload, to the chart
  deck below the topics and watch it update live.

**Other**

- Broker statistics from `$SYS` topics, when the broker publishes them.
- Dark and light appearance, adjustable text size (`⌘+`, `⌘-`, `⌘0`).

## Requirements

- macOS 14 or later.
- To build: Xcode 15 or later (or the matching Swift toolchain).

## Build and run

```bash
git clone https://github.com/horizonteroot/topicscope.git
cd topicscope
./scripts/bundle.sh
open dist/TopicScope.app
```

`scripts/bundle.sh` builds a release binary, wraps it into
`dist/TopicScope.app` and signs it ad hoc. The app is not notarized, so if you
copy it to another Mac, open it the first time with right click → Open.

To run from the command line during development:

```bash
swift run TopicScope
```

## Usage notes

- A new profile subscribes to `#` and `$SYS/#`. Many public brokers ignore or
  throttle a `#` subscription; add narrower subscriptions under
  **Subscriptions** when nothing shows up.
- Connection profiles are stored in
  `~/Library/Application Support/TopicScope/connections.json`. The file is
  readable only by your user, but passwords are stored in it as plain text.
- Payloads larger than 20,000 bytes are truncated for display.
- Deleting a topic publishes an empty retained message to it, which is how a
  retained message is cleared on the broker.

## Resource usage

Figures measured on an Apple Silicon Mac with macOS 27, release build 0.1.0:

| | TopicScope |
| --- | --- |
| Application size | 8 MB |
| Processes | 1 |
| Memory, connected and showing live data | about 120 MB resident (38 MB own footprint) |
| Message intake (tree model only) | about 850,000 messages per second |
| Flattening a tree of 20,000 topics for display | 3 ms |

Incoming messages are buffered on the network thread and applied to the tree
in batches ten times per second, so the cost of drawing does not grow with the
message rate. With very large trees the refresh rate is lowered automatically.

## Development

```bash
swift build
swift test
```

The test suite covers the topic tree, the JSON formatter, the line diff, the
Sparkplug B decoder and profile storage. Tests that talk to a real broker are
skipped unless a broker is given:

```bash
TOPICSCOPE_TEST_BROKER=localhost:1883 swift test --filter BrokerIntegrationTests
```

Optional variables for those tests: `TOPICSCOPE_TEST_TLS=1`,
`TOPICSCOPE_TEST_WS=1` and `TOPICSCOPE_TEST_PATH=<websocket path>`.

Command line options that help while working on the interface:

| Option | Effect |
| --- | --- |
| `--connect <profile name>` | Connect to a saved profile at launch |
| `--demo` | Open the built-in demo at launch |
| `--feed` | Start on the live feed |
| `--tab value\|history\|publish` | Start on that inspector tab |
| `--light`, `--dark` | Use that appearance for this run |
| `--select <topic>` | Select a topic as soon as it appears |
| `--chart <topic>[:<json path>]` | Pin a chart (repeatable) |
| `--search <text>` | Start with a search |
| `--snapshot <directory>` | Render every window to a PNG file, then quit |
| `--snapshot-delay <seconds>` | Wait before taking the snapshot (default 8) |

Setting `TOPICSCOPE_PROFILES=<file>` makes the app use another profile file.

The icon is generated by `scripts/make-icon.swift`:

```bash
swift scripts/make-icon.swift /tmp/AppIcon.iconset
iconutil -c icns /tmp/AppIcon.iconset -o Resources/AppIcon.icns
```

### Project layout

| Path | Contents |
| --- | --- |
| `Sources/TopicScopeCore` | Topic tree, payload rendering, Sparkplug decoder, profiles, MQTT session |
| `Sources/TopicScope` | The SwiftUI application |
| `Tests/TopicScopeCoreTests` | Unit, performance and broker tests |
| `scripts` | Bundling and icon generation |

## Limitations

- macOS only.
- MQTT 3.1.1 only; MQTT 5 features are not exposed.
- Sparkplug B data sets and templates are shown as placeholders.
- No automatic updates.

## Acknowledgements

The basic workflow of TopicScope — a topic tree next to a detail pane — follows
the one popularised by [MQTT Explorer](https://mqtt-explorer.com) by Thomas
Nordquist. TopicScope is an independent implementation written from scratch:
it shares no code or assets with MQTT Explorer and is not affiliated with it.

TopicScope uses [MQTT NIO](https://github.com/swift-server-community/mqtt-nio)
and [SwiftNIO](https://github.com/apple/swift-nio), both under the Apache
License 2.0.

## License

[MIT](LICENSE)
