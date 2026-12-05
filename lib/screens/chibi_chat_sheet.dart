import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chibi_catalog.dart';
import '../models/chibi_models.dart';
import '../providers/ai_meal_provider.dart';
import '../providers/chibi_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/gamification_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/water_provider.dart';
import '../utils/app_colors.dart';
import '../widgets/chibi_avatar_sprite.dart';
import 'chibi_shop_screen.dart';

/// Bottom-sheet AI chat experience hosted by the active [ChibiCompanion].
class ChibiChatSheet extends ConsumerStatefulWidget {
  const ChibiChatSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ChibiChatSheet(),
    );
  }

  @override
  ConsumerState<ChibiChatSheet> createState() => _ChibiChatSheetState();
}

class _ChibiChatSheetState extends ConsumerState<ChibiChatSheet> {
  static const List<String> _quickPrompts = [
    'Co zjeść za brakujące makro?',
    'Oceń mój dzisiejszy dzień',
    'Szybka przekąska z białkiem',
    'Pomysł na fit słodkie',
  ];

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String? _errorMessage;

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _inputController.text).trim();
    if (text.isEmpty || ref.read(chibiChatLoadingProvider)) return;

    if (overrideText == null) {
      _inputController.clear();
    }

    setState(() => _errorMessage = null);
    ref.read(chibiChatLoadingProvider.notifier).state = true;
    _scrollToBottom();

    try {
      await ref.read(chibiProvider.notifier).sendMessage(
            text: text,
            aiService: ref.read(aiMealServiceProvider),
            profile: ref.read(userProfileProvider),
            diary: ref.read(diaryProvider),
            water: ref.read(waterProvider),
            streak: ref.read(streakProvider),
          );
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        ref.read(chibiChatLoadingProvider.notifier).state = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final state = ref.watch(chibiProvider);
    final activeChibi = findChibiById(state.activeChibiId);
    final messages = state.messagesForChibi(activeChibi.id);
    final isLoading = ref.watch(chibiChatLoadingProvider);

    final profile = ref.watch(userProfileProvider);
    final diary = ref.watch(diaryProvider);
    final streak = ref.watch(streakProvider);

    final remKcal = profile != null
        ? (profile.dailyCaloriesGoal - diary.totalCalories.round())
        : null;
    final remProtein = profile != null
        ? (profile.proteinGoalGrams - diary.totalProtein).round()
        : null;

    final sheetBg = isDark ? AppColors.darkBackground : Colors.white;
    final cardBg = isDark ? AppColors.darkCard : const Color(0xFFF8FAFC);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              // Drag handle
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),

              // Header with animated sprite, coins, Shop and Clear buttons
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
                child: Row(
                  children: [
                    ChibiAvatarSprite(
                      chibi: activeChibi,
                      equippedBySlot: state.equippedBySlot,
                      mood: isLoading
                          ? ChibiMood.shy
                          : (_errorMessage != null
                              ? ChibiMood.shocked
                              : (state.lastCelebration != null
                                  ? ChibiMood.happy
                                  : ChibiMood.wink)),
                      size: 56,
                      celebration: state.lastCelebration,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeChibi.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            activeChibi.roleTitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: activeChibi.accentColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withOpacity(0.4),
                        ),
                      ),
                      child: Text(
                        '🪙 ${state.coins}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ChibiShopScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.storefront_rounded, size: 18),
                      label: const Text('Sklep'),
                      style: TextButton.styleFrom(
                        foregroundColor: activeChibi.accentColor,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                    if (messages.isNotEmpty)
                      IconButton(
                        tooltip: 'Wyczyść rozmowę',
                        icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                        onPressed: () =>
                            ref.read(chibiProvider.notifier).clearActiveChat(),
                      ),
                  ],
                ),
              ),

              // Compact live context bar synced with user's diary
              Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: activeChibi.accentColor.withOpacity(0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  profile != null
                      ? 'Pozostało: $remKcal kcal • ${remProtein}g białka • Passa: ${streak.currentStreak} dni'
                      : 'Dziś: ${diary.totalCalories.round()} kcal • Zjedzone białko: ${diary.totalProtein.round()}g',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: activeChibi.accentColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Chat history list
              Expanded(
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    if (messages.isEmpty)
                      _StarterGreetingCard(
                        chibi: activeChibi,
                        cardBg: cardBg,
                      ),
                    for (final msg in messages)
                      _ChatBubble(
                        message: msg,
                        accentColor: activeChibi.accentColor,
                        isDark: isDark,
                      ),
                    if (isLoading)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: activeChibi.accentColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${activeChibi.name} pisze...',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_errorMessage != null)
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.error.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.error.withOpacity(0.4),
                          ),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Quick suggestion chips
              SizedBox(
                height: 40,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickPrompts.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final prompt = _quickPrompts[idx];
                    return ActionChip(
                      label: Text(prompt, style: const TextStyle(fontSize: 12)),
                      onPressed: isLoading ? null : () => _send(prompt),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),

              // Input bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputController,
                        textInputAction: TextInputAction.send,
                        minLines: 1,
                        maxLines: 3,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText:
                              'Zapytaj ${activeChibi.name} o dietę lub zdrowie...',
                          filled: true,
                          fillColor: cardBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: isLoading ? null : () => _send(),
                      style: FilledButton.styleFrom(
                        backgroundColor: activeChibi.accentColor,
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(14),
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StarterGreetingCard extends StatelessWidget {
  final ChibiCompanion chibi;
  final Color cardBg;

  const _StarterGreetingCard({
    required this.chibi,
    required this.cardBg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: chibi.accentColor.withOpacity(0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            chibi.sampleQuote,
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            'Rozmawiam tylko o diecie, jedzeniu, makro, treningu i zdrowiu — inne tematy grzecznie odrzucam.',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChibiChatMessage message;
  final Color accentColor;
  final bool isDark;

  const _ChatBubble({
    required this.message,
    required this.accentColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isUser
                ? accentColor
                : (isDark ? AppColors.darkCard : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 18),
            ),
          ),
          child: Text(
            message.text,
            style: TextStyle(
              fontSize: 14,
              height: 1.38,
              color: isUser
                  ? Colors.white
                  : (isDark ? Colors.white : AppColors.lightTextPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
