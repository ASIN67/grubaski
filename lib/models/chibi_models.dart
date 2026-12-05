import 'dart:ui';

/// Contextual animation/mood states for Chibi sprites with multi-pose assets.
enum ChibiMood {
  normal,
  wave,
  happy,
  shy,
  shocked,
  wink,
  walk,
}

/// Distinguishes human Chibi coaches from animal Chibi pets.
enum ChibiCategory {
  character,
  pet;

  String get displayName {
    switch (this) {
      case ChibiCategory.character:
        return 'Postać';
      case ChibiCategory.pet:
        return 'Zwierzak';
    }
  }
}

/// Equip slot on the animated Chibi companion sprite.
enum ChibiAccessorySlot {
  head,
  eyes,
  companionItem,
  aura;

  String get displayName {
    switch (this) {
      case ChibiAccessorySlot.head:
        return 'Głowa';
      case ChibiAccessorySlot.eyes:
        return 'Okulary';
      case ChibiAccessorySlot.companionItem:
        return 'Atut w ręku';
      case ChibiAccessorySlot.aura:
        return 'Aura';
    }
  }
}

/// Static catalog definition for an unlockable AI Chibi companion.
class ChibiCompanion {
  final String id;
  final String name;
  final String roleTitle;
  final ChibiCategory category;
  final String assetPath;
  final int priceCoins;
  final int accentColorValue;
  final String personalitySummary;
  final String sampleQuote;
  final String systemStylePrompt;
  final String offTopicRefusalSample;
  final List<String> idleQuips;
  final List<String> snackReactions;
  final Map<ChibiMood, String> moodAssets;
  final bool isSecret;

  const ChibiCompanion({
    required this.id,
    required this.name,
    required this.roleTitle,
    required this.category,
    required this.assetPath,
    required this.priceCoins,
    required this.accentColorValue,
    required this.personalitySummary,
    required this.sampleQuote,
    required this.systemStylePrompt,
    required this.offTopicRefusalSample,
    required this.idleQuips,
    required this.snackReactions,
    this.moodAssets = const {},
    this.isSecret = false,
  });

  /// Returns pose-specific PNG asset if defined for [mood], else [assetPath].
  String assetForMood(ChibiMood mood) => moodAssets[mood] ?? assetPath;

  Color get accentColor => Color(accentColorValue);
  bool get isStarterFree => priceCoins <= 0;
}

/// Static catalog definition for a wearable accessory or consumable snack.
class ChibiAccessory {
  final String id;
  final String name;
  final String description;
  final int priceCoins;
  final ChibiAccessorySlot? slot;
  final String emoji;
  final int badgeColorValue;
  final bool isConsumableSnack;

  const ChibiAccessory({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    this.slot,
    required this.emoji,
    required this.badgeColorValue,
    this.isConsumableSnack = false,
  });

  Color get badgeColor => Color(badgeColorValue);
}

/// Single persisted turn in a Chibi AI chat thread.
class ChibiChatMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final String chibiId;

  const ChibiChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
    required this.chibiId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'timestamp': timestamp.toIso8601String(),
        'chibiId': chibiId,
      };

  factory ChibiChatMessage.fromJson(Map<String, dynamic> json) {
    return ChibiChatMessage(
      id: (json['id'] ?? '').toString(),
      isUser: json['isUser'] == true,
      text: (json['text'] ?? '').toString(),
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      chibiId: (json['chibiId'] ?? 'chibi_maja').toString(),
    );
  }
}

/// Ledger entry recording earned or spent Chibi coins.
class CoinTransaction {
  final String id;
  final int amount;
  final String reason;
  final String dateKey;
  final DateTime timestamp;

  const CoinTransaction({
    required this.id,
    required this.amount,
    required this.reason,
    required this.dateKey,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'reason': reason,
        'dateKey': dateKey,
        'timestamp': timestamp.toIso8601String(),
      };

  factory CoinTransaction.fromJson(Map<String, dynamic> json) {
    return CoinTransaction(
      id: (json['id'] ?? '').toString(),
      amount: (json['amount'] is num) ? (json['amount'] as num).toInt() : 0,
      reason: (json['reason'] ?? '').toString(),
      dateKey: (json['dateKey'] ?? '').toString(),
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Ephemeral event driving joy hop / sparkle bursts and toast bubbles.
class ChibiCelebrationEvent {
  final String id;
  final String message;
  final int coinsDelta;
  final String emoji;
  final bool isSnack;

  const ChibiCelebrationEvent({
    required this.id,
    required this.message,
    required this.coinsDelta,
    this.emoji = '✨',
    this.isSnack = false,
  });
}

/// Complete persisted state for the Chibi wallet, shop unlocks, overlay position, and chat history.
class ChibiWalletState {
  static const String starterChibiId = 'chibi_maja';
  static const int starterCoins = 100;
  static const int maxHistoryEntries = 40;
  static const int maxChatMessagesPerChibi = 16;

  final int coins;
  final Set<String> unlockedChibiIds;
  final String activeChibiId;
  final Set<String> ownedAccessoryIds;
  final Map<String, String> equippedBySlot;
  final Set<String> awardedRewardKeys;
  final List<CoinTransaction> history;
  final Map<String, List<ChibiChatMessage>> chatHistoryByChibi;
  final bool isFloatingVisible;
  final bool isCollapsed;
  final bool dockOnRight;
  final double verticalPositionFraction;
  final ChibiCelebrationEvent? lastCelebration;

  const ChibiWalletState({
    this.coins = starterCoins,
    this.unlockedChibiIds = const {starterChibiId},
    this.activeChibiId = starterChibiId,
    this.ownedAccessoryIds = const {},
    this.equippedBySlot = const {},
    this.awardedRewardKeys = const {},
    this.history = const [],
    this.chatHistoryByChibi = const {},
    this.isFloatingVisible = true,
    this.isCollapsed = false,
    this.dockOnRight = true,
    this.verticalPositionFraction = 0.72,
    this.lastCelebration,
  });

  List<ChibiChatMessage> messagesForChibi(String chibiId) =>
      chatHistoryByChibi[chibiId] ?? const [];

  ChibiWalletState copyWith({
    int? coins,
    Set<String>? unlockedChibiIds,
    String? activeChibiId,
    Set<String>? ownedAccessoryIds,
    Map<String, String>? equippedBySlot,
    Set<String>? awardedRewardKeys,
    List<CoinTransaction>? history,
    Map<String, List<ChibiChatMessage>>? chatHistoryByChibi,
    bool? isFloatingVisible,
    bool? isCollapsed,
    bool? dockOnRight,
    double? verticalPositionFraction,
    ChibiCelebrationEvent? lastCelebration,
    bool clearCelebration = false,
  }) {
    return ChibiWalletState(
      coins: coins ?? this.coins,
      unlockedChibiIds: unlockedChibiIds ?? this.unlockedChibiIds,
      activeChibiId: activeChibiId ?? this.activeChibiId,
      ownedAccessoryIds: ownedAccessoryIds ?? this.ownedAccessoryIds,
      equippedBySlot: equippedBySlot ?? this.equippedBySlot,
      awardedRewardKeys: awardedRewardKeys ?? this.awardedRewardKeys,
      history: history ?? this.history,
      chatHistoryByChibi: chatHistoryByChibi ?? this.chatHistoryByChibi,
      isFloatingVisible: isFloatingVisible ?? this.isFloatingVisible,
      isCollapsed: isCollapsed ?? this.isCollapsed,
      dockOnRight: dockOnRight ?? this.dockOnRight,
      verticalPositionFraction:
          (verticalPositionFraction ?? this.verticalPositionFraction)
              .clamp(0.10, 0.88),
      lastCelebration:
          clearCelebration ? null : (lastCelebration ?? this.lastCelebration),
    );
  }

  Map<String, dynamic> toJson() {
    final serializedChats = <String, dynamic>{};
    chatHistoryByChibi.forEach((chibiId, msgs) {
      serializedChats[chibiId] = msgs.map((m) => m.toJson()).toList();
    });

    return {
      'coins': coins,
      'unlockedChibiIds': unlockedChibiIds.toList(),
      'activeChibiId': activeChibiId,
      'ownedAccessoryIds': ownedAccessoryIds.toList(),
      'equippedBySlot': equippedBySlot,
      'awardedRewardKeys': awardedRewardKeys.toList(),
      'history': history.map((t) => t.toJson()).toList(),
      'chatHistoryByChibi': serializedChats,
      'isFloatingVisible': isFloatingVisible,
      'isCollapsed': isCollapsed,
      'dockOnRight': dockOnRight,
      'verticalPositionFraction': verticalPositionFraction,
    };
  }

  factory ChibiWalletState.fromJson(Map<String, dynamic> json) {
    final unlocked = (json['unlockedChibiIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toSet() ??
        {starterChibiId};
    if (!unlocked.contains(starterChibiId)) {
      unlocked.add(starterChibiId);
    }

    final rawActive = (json['activeChibiId'] ?? starterChibiId).toString();
    final active = unlocked.contains(rawActive) ? rawActive : starterChibiId;

    final rawEquipped =
        (json['equippedBySlot'] as Map<String, dynamic>?) ?? const {};
    final equipped = <String, String>{};
    rawEquipped.forEach((k, v) {
      equipped[k.toString()] = v.toString();
    });

    final rawChats =
        (json['chatHistoryByChibi'] as Map<String, dynamic>?) ?? const {};
    final chats = <String, List<ChibiChatMessage>>{};
    rawChats.forEach((k, v) {
      if (v is List) {
        chats[k.toString()] = v
            .whereType<Map>()
            .map((m) => ChibiChatMessage.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    });

    final rawHistory = (json['history'] as List<dynamic>?) ?? const [];
    final parsedHistory = rawHistory
        .whereType<Map>()
        .map((m) => CoinTransaction.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    return ChibiWalletState(
      coins: (json['coins'] is num)
          ? (json['coins'] as num).toInt().clamp(0, 9999999)
          : starterCoins,
      unlockedChibiIds: unlocked,
      activeChibiId: active,
      ownedAccessoryIds: (json['ownedAccessoryIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toSet() ??
          const {},
      equippedBySlot: equipped,
      awardedRewardKeys: (json['awardedRewardKeys'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toSet() ??
          const {},
      history: parsedHistory,
      chatHistoryByChibi: chats,
      isFloatingVisible: json['isFloatingVisible'] != false,
      isCollapsed: json['isCollapsed'] == true,
      dockOnRight: json['dockOnRight'] != false,
      verticalPositionFraction: (json['verticalPositionFraction'] is num)
          ? (json['verticalPositionFraction'] as num).toDouble().clamp(0.10, 0.88)
          : 0.72,
    );
  }
}
