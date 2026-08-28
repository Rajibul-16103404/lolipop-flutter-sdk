import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/chat_message.dart';
import '../models/gift_event.dart';
import '../models/pk_battle_state.dart';

class LolipopClient {
  // Video Renderers
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRendererA = RTCVideoRenderer();
  final RTCVideoRenderer remoteRendererB = RTCVideoRenderer();

  // Internal WebRTC & Network State
  RTCPeerConnection? _peerConnection;
  RTCDataChannel? _dataChannel;
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSubscription;
  MediaStream? _localStream;

  bool _isHost = false;
  bool _isAudioMuted = false;
  bool _isVideoMuted = false;
  bool _isFrontCamera = true;
  String? _currentRoomId;
  String? _currentPeerId;
  PkBattleState? _lastBattleState;

  // Reactive Stream Controllers
  final _chatMessageController = StreamController<ChatMessage>.broadcast();
  final _giftEventController = StreamController<GiftEvent>.broadcast();
  final _pkBattleController = StreamController<PkBattleState>.broadcast();
  final _peerJoinedController = StreamController<String>.broadcast();
  final _peerLeftController = StreamController<String>.broadcast();
  final _battleInviteController = StreamController<Map<String, dynamic>>.broadcast();
  final _connectionStateController = StreamController<RTCPeerConnectionState>.broadcast();

  // Stream Getters
  Stream<ChatMessage> get onChatMessage => _chatMessageController.stream;
  Stream<GiftEvent> get onGiftReceived => _giftEventController.stream;
  Stream<PkBattleState> get onPkBattleUpdate => _pkBattleController.stream;
  Stream<String> get onPeerJoined => _peerJoinedController.stream;
  Stream<String> get onPeerLeft => _peerLeftController.stream;
  Stream<Map<String, dynamic>> get onBattleInvite => _battleInviteController.stream;
  Stream<RTCPeerConnectionState> get onConnectionState => _connectionStateController.stream;

  // Status Getters
  bool get isHost => _isHost;
  bool get isAudioMuted => _isAudioMuted;
  bool get isVideoMuted => _isVideoMuted;
  bool get isFrontCamera => _isFrontCamera;
  String? get roomId => _currentRoomId;
  String? get peerId => _currentPeerId;
  PkBattleState? get currentBattleState => _lastBattleState;

  /// Pre-initialize video renderers before widget attachment.
  Future<void> initialize() async {
    await localRenderer.initialize();
    await remoteRendererA.initialize();
    await remoteRendererB.initialize();
  }

  /// Connect to the Lolipop WebRTC SFU Server.
  Future<void> connect({
    required String wsUrl,
    required String roomId,
    required String peerId,
    required bool isHost,
    List<Map<String, dynamic>>? iceServers,
  }) async {
    _isHost = isHost;
    _currentRoomId = roomId;
    _currentPeerId = peerId;

    // 1. Configure WebRTC PeerConnection with STUN/TURN
    final rtcConfig = <String, dynamic>{
      'iceServers': iceServers ?? [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ],
      'sdpSemantics': 'unified-plan',
    };

    _peerConnection = await createPeerConnection(rtcConfig);

    // Track Connection State
    _peerConnection!.onConnectionState = (state) {
      _connectionStateController.add(state);
      debugPrint('[LolipopClient] Connection State: $state');
    };

    // Forward Trickle ICE Candidates
    _peerConnection!.onIceCandidate = (candidate) {
      if (_wsChannel != null && candidate.candidate != null) {
        _sendWsMessage({
          'action': 'candidate',
          'payload': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        });
      }
    };

    // Route Incoming Remote Media Tracks (Solo or Dual-Host PK Battle)
    _peerConnection!.onTrack = (event) {
      debugPrint('[LolipopClient] Remote track received: ${event.track.kind}');
      if (event.streams.isNotEmpty) {
        final stream = event.streams[0];
        if (remoteRendererA.srcObject == null) {
          remoteRendererA.srcObject = stream;
        } else if (remoteRendererB.srcObject == null) {
          remoteRendererB.srcObject = stream;
        }
      }
    };

    // 2. Camera & Mic Capture for Hosts
    if (_isHost) {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 1280},
          'height': {'ideal': 720},
        },
      });

      localRenderer.srcObject = _localStream;

      // Add local media tracks to PeerConnection
      for (final track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }

      // Create WebRTC DataChannel for low-latency events
      final dcInit = RTCDataChannelInit()..ordered = true;
      _dataChannel = await _peerConnection!.createDataChannel('events', dcInit);
      _bindDataChannelListeners(_dataChannel!);
    } else {
      // Viewers listen for incoming DataChannels
      _peerConnection!.onDataChannel = (channel) {
        _dataChannel = channel;
        _bindDataChannelListeners(_dataChannel!);
      };
    }

    // 3. Connect WebSocket Signaling Channel
    final uri = Uri.parse(wsUrl);
    _wsChannel = WebSocketChannel.connect(uri);

    _wsSubscription = _wsChannel!.stream.listen(
      (dynamic data) => _handleSignalingMessage(data.toString()),
      onError: (dynamic error) => debugPrint('[LolipopClient] WS Error: $error'),
      onDone: () => debugPrint('[LolipopClient] WS Disconnected'),
    );

    // 4. Send Room Join Request
    _sendWsMessage({
      'action': 'join',
      'payload': {
        'roomId': roomId,
        'peerId': peerId,
        'role': _isHost ? 'host' : 'viewer',
      },
    });

    // 5. Create & Dispatch SDP Offer
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    _sendWsMessage({
      'action': 'offer',
      'payload': {
        'sdp': offer.sdp,
        'type': 'offer',
      },
    });
  }

  /// Ingests and routes signaling messages from Go SFU WebSocket.
  Future<void> _handleSignalingMessage(String raw) async {
    try {
      final Map<String, dynamic> msg = jsonDecode(raw) as Map<String, dynamic>;
      final action = msg['action']?.toString();
      final dynamic payload = msg['payload'];

      switch (action) {
        case 'answer':
          if (payload is Map<String, dynamic> && payload['sdp'] != null) {
            final desc = RTCSessionDescription(
              payload['sdp'].toString(),
              payload['type']?.toString() ?? 'answer',
            );
            await _peerConnection?.setRemoteDescription(desc);
          }
          break;

        case 'candidate':
          if (payload is Map<String, dynamic> && payload['candidate'] != null) {
            final candidate = RTCIceCandidate(
              payload['candidate'].toString(),
              payload['sdpMid']?.toString(),
              payload['sdpMLineIndex'] is int ? payload['sdpMLineIndex'] as int : int.tryParse(payload['sdpMLineIndex']?.toString() ?? '') ?? 0,
            );
            await _peerConnection?.addCandidate(candidate);
          }
          break;

        case 'peer-joined':
          if (payload is Map<String, dynamic>) {
            _peerJoinedController.add(payload['peerId']?.toString() ?? '');
          }
          break;

        case 'peer-left':
          if (payload is Map<String, dynamic>) {
            final leftPeerId = payload['peerId']?.toString() ?? '';
            _peerLeftController.add(leftPeerId);
          }
          break;

        case 'battle_invite':
          if (payload is Map<String, dynamic>) {
            _battleInviteController.add(payload);
          }
          break;

        case 'battle_start':
        case 'battle_score_update':
        case 'battle_timer_tick':
        case 'battle_result':
          if (payload is Map<String, dynamic>) {
            final battleState = PkBattleState.fromJson(payload);
            _lastBattleState = battleState;
            _pkBattleController.add(battleState);
          }
          break;

        case 'datachannel_fallback':
          if (payload is Map<String, dynamic> && payload['packet'] != null) {
            final packet = payload['packet'];
            if (packet is Map<String, dynamic>) {
              _routeDataPacket(packet);
            }
          }
          break;
      }
    } catch (e) {
      debugPrint('[LolipopClient] Error handling signaling message: $e');
    }
  }

  /// Attach event listeners to WebRTC DataChannel.
  void _bindDataChannelListeners(RTCDataChannel channel) {
    channel.onMessage = (data) {
      if (data.isBinary) return;
      try {
        final Map<String, dynamic> packet = jsonDecode(data.text) as Map<String, dynamic>;
        _routeDataPacket(packet);
      } catch (e) {
        debugPrint('[LolipopClient] Error parsing DataChannel packet: $e');
      }
    };
  }

  /// Routes inbound data packets to appropriate stream controllers.
  void _routeDataPacket(Map<String, dynamic> packet) {
    final type = packet['type']?.toString();
    final dynamic rawPayload = packet['payload'];
    final Map<String, dynamic> payload = (rawPayload is Map<String, dynamic>)
        ? rawPayload
        : (rawPayload is String ? (jsonDecode(rawPayload) as Map<String, dynamic>) : <String, dynamic>{});

    switch (type) {
      case 'chat_message':
        _chatMessageController.add(ChatMessage.fromJson(payload));
        break;

      case 'gift_event':
        _giftEventController.add(GiftEvent.fromJson(payload));
        break;

      case 'battle_score_update':
      case 'battle_timer_tick':
      case 'battle_result':
        final battleState = PkBattleState.fromJson(payload);
        _lastBattleState = battleState;
        _pkBattleController.add(battleState);
        break;
    }
  }

  /// Send in-stream text chat message.
  void sendChatMessage(String message, {String? senderName}) {
    if (message.trim().isEmpty || _currentPeerId == null) return;

    final chat = ChatMessage(
      senderId: _currentPeerId!,
      senderName: senderName ?? _currentPeerId!,
      message: message.trim(),
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    _dispatchDataPacket('chat_message', chat.toJson());
    _chatMessageController.add(chat);
  }

  /// Send live gift to a stream host.
  void sendGift({
    required String giftId,
    required String giftName,
    required int value,
    required String receiverHostId,
    String? senderName,
  }) {
    if (_currentPeerId == null) return;

    final gift = GiftEvent(
      giftId: giftId,
      giftName: giftName,
      senderId: _currentPeerId!,
      senderName: senderName ?? _currentPeerId!,
      receiverHostId: receiverHostId,
      points: value,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    _dispatchDataPacket('gift_event', gift.toJson());
    _giftEventController.add(gift);
  }

  /// Initiate dual-host PK battle invitation.
  void inviteBattle({
    required String targetHostId,
    required String targetRoomId,
    int durationSec = 180,
    int punishmentSec = 60,
  }) {
    if (_currentPeerId == null || _currentRoomId == null) return;

    _sendWsMessage({
      'action': 'battle:invite',
      'payload': {
        'hostAId': _currentPeerId,
        'roomAId': _currentRoomId,
        'hostBId': targetHostId,
        'roomBId': targetRoomId,
        'durationSec': durationSec,
        'punishmentSec': punishmentSec,
      },
    });
  }

  /// Accept an incoming PK battle invite.
  void acceptBattle(String sessionId) {
    if (_currentPeerId == null) return;

    _sendWsMessage({
      'action': 'battle:accept',
      'payload': {
        'sessionId': sessionId,
        'hostBId': _currentPeerId,
      },
    });
  }

  /// Reject an incoming PK battle invite.
  void rejectBattle(String sessionId, [String reason = 'Declined']) {
    if (_currentPeerId == null) return;

    _sendWsMessage({
      'action': 'battle:reject',
      'payload': {
        'sessionId': sessionId,
        'hostBId': _currentPeerId,
        'reason': reason,
      },
    });
  }

  /// Dispatches DataPacket via WebRTC DataChannel, or falls back to WebSocket signaling.
  void _dispatchDataPacket(String type, Map<String, dynamic> payload) {
    final packet = {
      'type': type,
      'payload': payload,
      'from': _currentPeerId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    if (_dataChannel != null && _dataChannel!.state == RTCDataChannelState.RTCDataChannelOpen) {
      _dataChannel!.send(RTCDataChannelMessage(jsonEncode(packet)));
    } else {
      _sendWsMessage({
        'action': type == 'gift_event' ? 'battle:score' : 'datachannel_fallback',
        'payload': packet,
      });
    }
  }

  void _sendWsMessage(Map<String, dynamic> data) {
    if (_wsChannel != null) {
      _wsChannel!.sink.add(jsonEncode(data));
    }
  }

  /// Switch between front and back cameras.
  Future<void> switchCamera() async {
    if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
      final videoTrack = _localStream!.getVideoTracks()[0];
      await Helper.switchCamera(videoTrack);
      _isFrontCamera = !_isFrontCamera;
    }
  }

  /// Toggle audio microphone mute.
  void toggleAudio() {
    if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
      final audioTrack = _localStream!.getAudioTracks()[0];
      _isAudioMuted = !_isAudioMuted;
      audioTrack.enabled = !_isAudioMuted;
    }
  }

  /// Toggle local camera video feed.
  void toggleVideo() {
    if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
      final videoTrack = _localStream!.getVideoTracks()[0];
      _isVideoMuted = !_isVideoMuted;
      videoTrack.enabled = !_isVideoMuted;
    }
  }

  /// Clean disconnect and release all hardware/network resources.
  Future<void> disconnect() async {
    if (_currentRoomId != null && _currentPeerId != null && _wsChannel != null) {
      _sendWsMessage({
        'action': 'leave',
        'payload': {'roomId': _currentRoomId, 'peerId': _currentPeerId},
      });
    }

    await _wsSubscription?.cancel();
    await _wsChannel?.sink.close();
    _wsChannel = null;

    await _dataChannel?.close();
    _dataChannel = null;

    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        await track.stop();
      }
      await _localStream?.dispose();
      _localStream = null;
    }

    localRenderer.srcObject = null;
    remoteRendererA.srcObject = null;
    remoteRendererB.srcObject = null;

    await _peerConnection?.close();
    _peerConnection = null;

    _lastBattleState = null;
  }

  /// Completely dispose renderers and close stream controllers.
  Future<void> dispose() async {
    await disconnect();

    await localRenderer.dispose();
    await remoteRendererA.dispose();
    await remoteRendererB.dispose();

    await _chatMessageController.close();
    await _giftEventController.close();
    await _pkBattleController.close();
    await _peerJoinedController.close();
    await _peerLeftController.close();
    await _battleInviteController.close();
    await _connectionStateController.close();
  }
}
