import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chibi_catalog.dart';
import '../models/chibi_models.dart';
import '../models/models.dart';
import '../providers/chibi_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/gamification_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/water_provider.dart';
import '../screens/chibi_chat_sheet.dart';
import '../utils/app_colors.dart';
import 'chibi_avatar_sprite.dart';

/// Wraps top-level navigation tabs with a persistent, draggable, animated Chibi
/// helper that floats smoothly across screens, awards coins automatically on
/// healthy progress, and opens the diet-only AI chat on tap.
class FloatingChibiOverlay extends ConsumerStatefulWidget {
  final Widget child;
  final bool? enableContinuousAnimations;

  const FloatingChibiOverlay({
    super.key,
    required this.child,
    this.enableContinuousAnimations,
  });

  @override
  ConsumerState<FloatingChibiOverlay> createState() =>
      _FloatingChibiOverlayState();
}

class _FloatingChibiOverlayState extends ConsumerState<FloatingChibiOverlay>
    with TickerProviderStateMixin {
  static const double _chibiSize = 78.0;
  static const double _edgePadding = 10.0;

  late final AnimationController _snapController;
  late final AnimationController _tapBounceController;

  Offset? _dragOffset;
  Offset? _snapStartOffset;
  Offset? _snapTargetOffset;
  double _dragTiltRad = 0.0;
  bool _isDragging = false;
  bool _rewardEvalScheduled = false;

  String? _speechBubbleText;
  Timer? _speechTimer;
  String? _lastShownCelebrationId;

  bool get _allowTimers {
    final override = widget.enableContinuousAnimations;
    if (override != null) return override;
    return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController.unbounded(vsync: this)
      ..addListener(_onSnapTick);
    _tapBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _scheduleRewardEvaluation();
  }

  @override
  void dispose() {
    _speechTimer?.cancel();
    _snapController.dispose();
    _tapBounceController.dispose();
    super.dispose();
  }

  void _onSnapTick() {
    final start = _snapStartOffset;
    final target = _snapTargetOffset;
    if (start == null || target == null) return;
    final t = _snapController.value;
    setState(() {
      _dragOffset = Offset(
        start.dx + (target.dx - start.dx) * t,
        start.dy + (target.dy - start.dy) * t,
      );
      _dragTiltRad = _dragTiltRad * (1.0 - t.clamp(0.0, 1.0));
    });
  }

  void _scheduleRewardEvaluation() {
    if (_rewardEvalScheduled) return;
    _rewardEvalScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rewardEvalScheduled = false;
      if (!mounted) return;
      final profile = ref.read(userProfileProvider);
      final diary = ref.read(diaryProvider);
      final water = ref.read(waterProvider);
      final streak = ref.read(streakProvider);
      ref.read(chibiProvider.notifier).evaluateAndGrantTodayRewards(
            profile: profile,
            diary: diary,
            water: water,
            streak: streak,
          );
    });
  }

  void _showSpeechBubble(String text, {int seconds = 4}) {
    _speechTimer?.cancel();
    setState(() {
      _speechBubbleText = text;
    });
    if (_allowTimers) {
      _speechTimer = Timer(Duration(seconds: seconds), () {
        if (!mounted) return;
        setState(() {
          _speechBubbleText = null;
        });
      });
    }
  }

  Offset _restingOffset(Size viewport, EdgeInsets safePadding, ChibiWalletState s) {
    final minX = _edgePadding + safePadding.left;
    final maxX =
        math.max(minX, viewport.width - _chibiSize - _edgePadding - safePadding.right);
    final minY = safePadding.top + 12.0;
    final maxY = math.max(
      minY,
      viewport.height - _chibiSize * 1.15 - safePadding.bottom - 14.0,
    );
    final x = s.dockOnRight ? maxX : minX;
    final y = minY + (maxY - minY) * s.verticalPositionFraction;
    return Offset(x, y);
  }

  void _onPanStart(DragStartDetails details, Offset currentOffset) {
    _snapController.stop();
    setState(() {
      _isDragging = true;
      _dragOffset = currentOffset;
      _dragTiltRad = 0.0;
    });
  }

  void _onPanUpdate(
    DragUpdateDetails details,
    Size viewport,
    EdgeInsets safePadding,
  ) {
    final minX = 4.0 + safePadding.left;
    final maxX = math.max(
      minX,
      viewport.width - _chibiSize - 4.0 - safePadding.right,
    );
    final minY = safePadding.top + 8.0;
    final maxY = math.max(
      minY,
      viewport.height - _chibiSize * 1.15 - safePadding.bottom - 8.0,
    );

    final base = _dragOffset ?? Offset(maxX, minY);
    final nextX = (base.dx + details.delta.dx).clamp(minX, maxX);
    final nextY = (base.dy + details.delta.dy).clamp(minY, maxY);

    final targetTilt = (details.delta.dx * 0.024).clamp(-0.24, 0.24);
    setState(() {
      _dragOffset = Offset(nextX, nextY);
      _dragTiltRad = _dragTiltRad * 0.6 + targetTilt * 0.4;
    });
  }

  void _onPanEnd(
    DragEndDetails details,
    Size viewport,
    EdgeInsets safePadding,
  ) {
    final current = _dragOffset;
    if (current == null) {
      setState(() {
        _isDragging = false;
        _dragTiltRad = 0.0;
      });
      return;
    }

    final minX = _edgePadding + safePadding.left;
    final maxX = math.max(
      minX,
      viewport.width - _chibiSize - _edgePadding - safePadding.right,
    );
    final minY = safePadding.top + 12.0;
    final maxY = math.max(
      minY,
      viewport.height - _chibiSize * 1.15 - safePadding.bottom - 14.0,
    );

    final centerX = current.dx + _chibiSize / 2;
    final dockOnRight = centerX >= viewport.width / 2;
    final targetX = dockOnRight ? maxX : minX;
    final targetY = current.dy.clamp(minY, maxY);
    final vFrac = maxY > minY ? ((targetY - minY) / (maxY - minY)).clamp(0.0, 1.0) : 0.72;

    ref.read(chibiProvider.notifier).updateDockPosition(
          dockOnRight: dockOnRight,
          verticalPositionFraction: vFrac,
        );

    _snapStartOffset = current;
    _snapTargetOffset = Offset(targetX, targetY);

    setState(() {
      _isDragging = false;
    });

    const spring = SpringDescription(
      mass: 1.0,
      stiffness: 280.0,
      damping: 20.0,
    );
    final sim = SpringSimulation(spring, 0.0, 1.0, 1.8);
    _snapController.animateWith(sim).whenCompleteOrCancel(() {
      if (!mounted) return;
      setState(() {
        _dragOffset = null;
        _snapStartOffset = null;
        _snapTargetOffset = null;
        _dragTiltRad = 0.0;
      });
    });
  }

  Future<void> _handleTapChibi() async {
    _tapBounceController.forward(from: 0);
    await ChibiChatSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(diaryProvider, (_, __) => _scheduleRewardEvaluation());
    ref.listen(waterProvider, (_, __) => _scheduleRewardEvaluation());
    ref.listen(streakProvider, (_, __) => _scheduleRewardEvaluation());
    ref.listen(userProfileProvider, (_, __) => _scheduleRewardEvaluation());

    final chibiState = ref.watch(chibiProvider);
    final celebration = chibiState.lastCelebration;
    if (celebration != null && celebration.id != _lastShownCelebrationId) {
      _lastShownCelebrationId = celebration.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showSpeechBubble('${celebration.emoji} ${celebration.message}',
            seconds: 5);
      });
    }

    if (!chibiState.isFloatingVisible) {
      return widget.child;
    }

    final activeChibi = findChibiById(chibiState.activeChibiId);
    final profile = ref.watch(userProfileProvider);
    final diary = ref.watch(diaryProvider);
    final water = ref.watch(waterProvider);

    ChibiMood contextualMood = ChibiMood.normal;
    if (_isDragging) {
      contextualMood = ChibiMood.walk;
    } else if (_speechBubbleText != null && celebration != null) {
      contextualMood = ChibiMood.happy;
    } else if (profile != null) {
      final target = profile.dailyCaloriesGoal;
      final kcal = diary.totalCalories;
      final waterRatio =
          profile.waterGoalMl > 0 ? water.amountMl / profile.waterGoalMl : 1.0;
      final overLimit = profile.goal != WeightGoal.surplus &&
          target > 0 &&
          kcal > target + 250;
      if (overLimit ||
          (DateTime.now().hour >= 20 && waterRatio < 0.30)) {
        contextualMood = ChibiMood.shocked;
      } else if (target > 0 &&
          kcal >= target * 0.85 &&
          diary.totalProtein >= profile.proteinGoalGrams * 0.90) {
        contextualMood = ChibiMood.happy;
      } else if (kcal <= 0) {
        contextualMood = ChibiMood.wave;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final safePadding = MediaQuery.paddingOf(context);
        final restOffset = _restingOffset(viewport, safePadding, chibiState);

        if (chibiState.isCollapsed) {
          final topY = (safePadding.top + 12.0) +
              (math.max(
                      0.0,
                      viewport.height -
                          90 -
                          safePadding.top -
                          safePadding.bottom) *
                  chibiState.verticalPositionFraction);

          return Stack(
            children: [
              widget.child,
              Positioned(
                top: topY,
                right: chibiState.dockOnRight ? 0 : null,
                left: chibiState.dockOnRight ? null : 0,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('chibi_expand_pill'),
                    borderRadius: BorderRadius.horizontal(
                      left: chibiState.dockOnRight
                          ? const Radius.circular(20)
                          : Radius.zero,
                      right: chibiState.dockOnRight
                          ? Radius.zero
                          : const Radius.circular(20),
                    ),
                    onTap: () =>
                        ref.read(chibiProvider.notifier).setCollapsed(false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surface
                            .withOpacity(0.88),
                        borderRadius: BorderRadius.horizontal(
                          left: chibiState.dockOnRight
                              ? const Radius.circular(20)
                              : Radius.zero,
                          right: chibiState.dockOnRight
                              ? Radius.zero
                              : const Radius.circular(20),
                        ),
                        border: Border.all(
                          color: activeChibi.accentColor.withOpacity(0.45),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.16),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            chibiState.dockOnRight
                                ? Icons.chevron_left_rounded
                                : Icons.chevron_right_rounded,
                            size: 18,
                            color: activeChibi.accentColor,
                          ),
                          const SizedBox(width: 2),
                          ClipOval(
                            child: Image.asset(
                              activeChibi.assetPath,
                              width: 26,
                              height: 26,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.face_rounded, size: 22),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final activeOffset = _dragOffset ?? restOffset;
        final isOnRightHalf =
            activeOffset.dx + _chibiSize / 2 >= viewport.width / 2;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,

            // Non-blocking mini speech bubble pointing inwards from Chibi
            if (_speechBubbleText != null)
              Positioned(
                top: math.max(safePadding.top + 8, activeOffset.dy - 8),
                left: isOnRightHalf ? null : activeOffset.dx + _chibiSize + 6,
                right: isOnRightHalf
                    ? (viewport.width - activeOffset.dx) + 6
                    : null,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _speechBubbleText == null ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 220),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.min(220, viewport.width * 0.56),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B).withOpacity(0.96)
                              : Colors.white.withOpacity(0.97),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color:
                                activeChibi.accentColor.withOpacity(0.45),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.16),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Text(
                          _speechBubbleText!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: isDark ? Colors.white : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Draggable, spring-animated floating Chibi sprite
            Positioned(
              left: activeOffset.dx,
              top: activeOffset.dy,
              child: GestureDetector(
                key: const Key('floating_chibi_widget'),
                onTap: _handleTapChibi,
                onPanStart: (d) => _onPanStart(d, activeOffset),
                onPanUpdate: (d) => _onPanUpdate(d, viewport, safePadding),
                onPanEnd: (d) => _onPanEnd(d, viewport, safePadding),
                child: AnimatedBuilder(
                  animation: _tapBounceController,
                  builder: (context, child) {
                    final tapT = _tapBounceController.value;
                    final tapScale = tapT > 0 && tapT < 1
                        ? 1.0 + math.sin(tapT * math.pi) * 0.14
                        : 1.0;
                    final dragScale = _isDragging ? 1.07 : 1.0;

                    return Transform.rotate(
                      angle: _dragTiltRad,
                      child: Transform.scale(
                        scale: tapScale * dragScale,
                        child: child,
                      ),
                    );
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ChibiAvatarSprite(
                        chibi: activeChibi,
                        equippedBySlot: chibiState.equippedBySlot,
                        mood: contextualMood,
                        size: _chibiSize,
                        enableContinuousAnimations:
                            widget.enableContinuousAnimations,
                        enableAutonomousEmotes: true,
                        celebration: celebration,
                        onAutonomousQuip: (quip) {
                          if (!_isDragging && _speechBubbleText == null) {
                            _showSpeechBubble(quip, seconds: 4);
                          }
                        },
                      ),

                      // Small edge-collapse toggle handle tucked on the top outer corner
                      Positioned(
                        top: 2,
                        right: isOnRightHalf ? -2 : null,
                        left: isOnRightHalf ? null : -2,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: const Key('chibi_collapse_button'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => ref
                                .read(chibiProvider.notifier)
                                .setCollapsed(true),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surface
                                    .withOpacity(0.85),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withOpacity(0.7),
                                ),
                              ),
                              child: Icon(
                                isOnRightHalf
                                    ? Icons.chevron_right_rounded
                                    : Icons.chevron_left_rounded,
                                size: 15,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
