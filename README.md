# Lolipop Live Flutter SDK (`lolipop_live_sdk`)

[![Pub Version](https://img.shields.io/pub/v/lolipop_live_sdk?style=flat-square)](https://pub.dev/packages/lolipop_live_sdk)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg?style=flat-square)](LICENSE)

Official, high-performance Flutter Client SDK for **Lolipop.live WebRTC SFU Media Server**, Live Streaming & Dual-Host PK Battle Engine. Direct replacement for Agora and LiveKit.

---

## ✨ Features

- ⚡ **Ultra-Low Latency Media Streaming**: Built on `flutter_webrtc` unified plan with hardware VP8/H.264 codecs.
- ⚔️ **Dual-Host PK Battle Engine**: Dynamic split-screen layout, synchronized countdown timer, and live score progress bars.
- 🚀 **Sub-millisecond DataChannel Event Bus**: In-stream chat, live gift animations, and PK battle state ticks without server lag.
- 🔄 **Front/Back Camera & Audio Controls**: Seamless camera switching, audio muting, and video pausing.
- 🛡️ **NAT & Firewall Traversal**: STUN and ephemeral Coturn TURN support out of the box.

---

## 📱 Platform Permissions Setup

### Android (`android/app/src/main/AndroidManifest.xml`)

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-feature android:name="android.hardware.camera" />
    <uses-feature android:name="android.hardware.camera.autofocus" />
    
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
    <uses-permission android:name="android.permission.BLUETOOTH" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
</manifest>
```

### iOS (`ios/Runner/Info.plist`)

```xml
<key>NSCameraUsageDescription</key>
<string>$(PRODUCT_NAME) requires camera access for live video streaming.</string>
<key>NSMicrophoneUsageDescription</key>
<string>$(PRODUCT_NAME) requires microphone access for live audio streaming.</string>
```

---

## 📦 Installation

Add `lolipop_live_sdk` to your Flutter project's `pubspec.yaml`:

```yaml
dependencies:
  lolipop_live_sdk:
    path: packages/lolipop_live_sdk # Or ^1.0.0 once published to pub.dev
```

---

## 🚀 Quick Start Example

```dart
import 'package:flutter/material.dart';
import 'package:lolipop_live_sdk/lolipop_live_sdk.dart';

class LiveStreamScreen extends StatefulWidget {
  final String roomId;
  final String peerId;
  final bool isHost;

  const LiveStreamScreen({
    Key? key,
    required this.roomId,
    required this.peerId,
    this.isHost = true,
  }) : super(key: key);

  @override
  State<LiveStreamScreen> createState() => _LiveStreamScreenState();
}

class _LiveStreamScreenState extends State<LiveStreamScreen> {
  final LolipopClient _client = LolipopClient();
  PkBattleState? _battleState;

  @override
  void initState() {
    super.initState();
    _initAndConnect();
  }

  Future<void> _initAndConnect() async {
    // 1. Initialize Video Renderers
    await _client.initialize();

    // 2. Listen to PK Battle Updates
    _client.onPkBattleUpdate.listen((state) {
      setState(() => _battleState = state);
    });

    // 3. Listen to Live Chat & Gift Events
    _client.onChatMessage.listen((chat) {
      debugPrint('New chat: ${chat.senderName}: ${chat.message}');
    });

    _client.onGiftReceived.listen((gift) {
      debugPrint('Gift received: ${gift.giftName} (+${gift.points} pts)');
    });

    // 4. Connect to SFU Server
    await _client.connect(
      wsUrl: 'ws://YOUR_SFU_SERVER_IP:8080/ws',
      roomId: widget.roomId,
      peerId: widget.peerId,
      isHost: widget.isHost,
    );

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07090E),
      body: Stack(
        children: [
          // Video Viewport (Solo or Split-Screen PK Battle)
          if (_battleState != null && _battleState!.isLive)
            Row(
              children: [
                Expanded(
                  child: LolipopVideoView(
                    renderer: widget.isHost ? _client.localRenderer : _client.remoteRendererA,
                    mirror: widget.isHost,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: LolipopVideoView(
                    renderer: _client.remoteRendererB,
                    placeholderText: 'Waiting for Host B...',
                  ),
                ),
              ],
            )
          else
            LolipopVideoView(
              renderer: widget.isHost ? _client.localRenderer : _client.remoteRendererA,
              mirror: widget.isHost,
              placeholderText: 'Connecting to live stream...',
            ),

          // PK Battle Live Score Bar (Top Overlay)
          if (_battleState != null && _battleState!.isLive)
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 0,
              right: 0,
              child: PkBattleScoreBar(state: _battleState!),
            ),

          // Control Bar (Bottom Overlay)
          Positioned(
            bottom: 24,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (widget.isHost) ...[
                  IconButton(
                    icon: const Icon(Icons.switch_camera, color: Colors.white),
                    onPressed: _client.switchCamera,
                  ),
                  IconButton(
                    icon: Icon(
                      _client.isAudioMuted ? Icons.mic_off : Icons.mic,
                      color: _client.isAudioMuted ? Colors.red : Colors.white,
                    ),
                    onPressed: () {
                      _client.toggleAudio();
                      setState(() {});
                    },
                  ),
                ],
                // Send Live Gift Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B)),
                  icon: const Text('🚀', style: TextStyle(fontSize: 18)),
                  label: const Text('Send Rocket (+100)'),
                  onPressed: () {
                    _client.sendGift(
                      giftId: 'rocket_99',
                      giftName: 'Rocket',
                      value: 100,
                      receiverHostId: 'host-1',
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
```

---

## 📄 License

MIT License. See [LICENSE](LICENSE) for details.
