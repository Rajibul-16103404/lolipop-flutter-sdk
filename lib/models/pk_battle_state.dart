enum BattleStatus {
  idle,
  invited,
  ongoing,
  punishment,
  ended;

  static BattleStatus fromString(String? status) {
    switch (status?.toLowerCase()) {
      case 'invited':
        return BattleStatus.invited;
      case 'ongoing':
        return BattleStatus.ongoing;
      case 'punishment':
        return BattleStatus.punishment;
      case 'ended':
        return BattleStatus.ended;
      default:
        return BattleStatus.idle;
    }
  }
}

class PkBattleState {
  final String sessionId;
  final String hostAId;
  final String hostBId;
  final String roomAId;
  final String roomBId;
  final int scoreA;
  final int scoreB;
  final int remainingSec;
  final int punishmentSec;
  final BattleStatus status;
  final String? winnerId;
  final bool isDraw;

  const PkBattleState({
    required this.sessionId,
    required this.hostAId,
    required this.hostBId,
    this.roomAId = '',
    this.roomBId = '',
    required this.scoreA,
    required this.scoreB,
    required this.remainingSec,
    this.punishmentSec = 0,
    required this.status,
    this.winnerId,
    this.isDraw = false,
  });

  bool get isOngoing => status == BattleStatus.ongoing;
  bool get isPunishment => status == BattleStatus.punishment;
  bool get isEnded => status == BattleStatus.ended;
  bool get isLive => isOngoing || isPunishment;

  /// Calculate percentage of Score A relative to total score (10% to 90% range for visual bar)
  double get scoreAPercentage {
    final total = scoreA + scoreB;
    if (total <= 0) return 0.5;
    final pct = scoreA / total;
    return pct.clamp(0.1, 0.9);
  }

  /// Formats remaining countdown into MM:SS
  String get formattedTimer {
    final minutes = (remainingSec ~/ 60).toString().padLeft(2, '0');
    final seconds = (remainingSec % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  factory PkBattleState.fromJson(Map<String, dynamic> json) {
    return PkBattleState(
      sessionId: json['sessionId']?.toString() ?? json['id']?.toString() ?? '',
      hostAId: json['hostAId']?.toString() ?? '',
      hostBId: json['hostBId']?.toString() ?? '',
      roomAId: json['roomAId']?.toString() ?? '',
      roomBId: json['roomBId']?.toString() ?? '',
      scoreA: (json['scoreA'] is int) ? json['scoreA'] as int : (int.tryParse(json['scoreA']?.toString() ?? '') ?? 0),
      scoreB: (json['scoreB'] is int) ? json['scoreB'] as int : (int.tryParse(json['scoreB']?.toString() ?? '') ?? 0),
      remainingSec: (json['remainingSec'] is int) ? json['remainingSec'] as int : (int.tryParse(json['remainingSec']?.toString() ?? '') ?? 0),
      punishmentSec: (json['punishmentSec'] is int) ? json['punishmentSec'] as int : (int.tryParse(json['punishmentSec']?.toString() ?? '') ?? 0),
      status: BattleStatus.fromString(json['state']?.toString() ?? json['status']?.toString()),
      winnerId: json['winnerId']?.toString(),
      isDraw: json['isDraw'] == true,
    );
  }

  PkBattleState copyWith({
    String? sessionId,
    String? hostAId,
    String? hostBId,
    String? roomAId,
    String? roomBId,
    int? scoreA,
    int? scoreB,
    int? remainingSec,
    int? punishmentSec,
    BattleStatus? status,
    String? winnerId,
    bool? isDraw,
  }) {
    return PkBattleState(
      sessionId: sessionId ?? this.sessionId,
      hostAId: hostAId ?? this.hostAId,
      hostBId: hostBId ?? this.hostBId,
      roomAId: roomAId ?? this.roomAId,
      roomBId: roomBId ?? this.roomBId,
      scoreA: scoreA ?? this.scoreA,
      scoreB: scoreB ?? this.scoreB,
      remainingSec: remainingSec ?? this.remainingSec,
      punishmentSec: punishmentSec ?? this.punishmentSec,
      status: status ?? this.status,
      winnerId: winnerId ?? this.winnerId,
      isDraw: isDraw ?? this.isDraw,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sessionId': sessionId,
      'hostAId': hostAId,
      'hostBId': hostBId,
      'roomAId': roomAId,
      'roomBId': roomBId,
      'scoreA': scoreA,
      'scoreB': scoreB,
      'remainingSec': remainingSec,
      'punishmentSec': punishmentSec,
      'state': status.name,
      'winnerId': winnerId,
      'isDraw': isDraw,
    };
  }

  @override
  String toString() => 'PkBattleState($sessionId: $status, $scoreA vs $scoreB, remaining: $remainingSec s)';
}
