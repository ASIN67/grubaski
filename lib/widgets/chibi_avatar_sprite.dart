import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/chibi_catalog.dart';
import '../models/chibi_models.dart';

/// Animated 2D Chibi companion widget with smooth breathing/bobbing,
/// dynamic shadow, equipped accessory overlays, celebration bursts,
/// and subtle periodic autonomous micro-actions.
class ChibiAvatarSprite extends StatefulWidget {
  final ChibiCompanion chibi;
  final Map<String, String> equippedBySlot;
  final ChibiMood mood;
  final double size;
  final bool animate;
  final bool enableAutonomousEmotes;
  final bool? enableContinuousAnimations;
  final ChibiCelebrationEvent? celebration;
  final ValueChanged<String>? onAutonomousQuip;

  const ChibiAvatarSprite({
    super.key,
    required this.chibi,
    this.equippedBySlot = const {},
    this.mood = ChibiMood.normal,
    this.size = 92,
    this.animate = true,
    this.enableAutonomousEmotes = false,
    this.enableContinuousAnimations,
    this.celebration,
    this.onAutonomousQuip,
  });

  @override
  State<ChibiAvatarSprite> createState() => _ChibiAvatarSpriteState();
}

enum _MicroEmoteKind { none, hopWiggle, curiousTilt, sparkleBurst }

class _ChibiAvatarSpriteState extends State<ChibiAvatarSprite>
    with TickerProviderStateMixin {
  static bool _isRunningInWidgetTest() =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  late final AnimationController _idleController;
  late final AnimationController _emoteController;
  late final AnimationController _particleController;

  Timer? _autonomousTimer;
  Timer? _moodResetTimer;
  final math.Random _rng = math.Random();
  _MicroEmoteKind _emoteKind = _MicroEmoteKind.none;
  ChibiMood? _temporaryMood;
  double _tiltDirection = 1.0;
  String _burstEmoji = '✨';
  String? _lastHandledCelebrationId;

  bool get _shouldAnimateContinuously {
    if (!widget.animate) return false;
    final override = widget.enableContinuousAnimations;
    if (override != null) return override;
    return !_isRunningInWidgetTest() && TickerMode.of(context);
  }

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2700),
    );
    _emoteController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _lastHandledCelebrationId = widget.celebration?.id;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant ChibiAvatarSprite oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate ||
        oldWidget.enableContinuousAnimations !=
            widget.enableContinuousAnimations ||
        oldWidget.enableAutonomousEmotes != widget.enableAutonomousEmotes) {
      _syncAnimationState();
    }
    final newCeleb = widget.celebration;
    if (newCeleb != null && newCeleb.id != _lastHandledCelebrationId) {
      _lastHandledCelebrationId = newCeleb.id;
      _triggerCelebrationBurst(newCeleb);
    }
  }

  void _syncAnimationState() {
    if (_shouldAnimateContinuously) {
      if (!_idleController.isAnimating) {
        _idleController.repeat();
      }
      if (widget.enableAutonomousEmotes && _autonomousTimer == null) {
        _scheduleNextAutonomousEmote();
      } else if (!widget.enableAutonomousEmotes) {
        _autonomousTimer?.cancel();
        _autonomousTimer = null;
      }
    } else {
      _idleController.stop();
      _autonomousTimer?.cancel();
      _autonomousTimer = null;
    }
  }

  void _scheduleNextAutonomousEmote() {
    _autonomousTimer?.cancel();
    if (!mounted ||
        !widget.enableAutonomousEmotes ||
        !_shouldAnimateContinuously) {
      return;
    }
    // Gentle 13-19s cadence so Chibi feels alive without becoming distracting.
    final delaySec = 13 + _rng.nextInt(7);
    _autonomousTimer = Timer(Duration(seconds: delaySec), () {
      if (!mounted) return;
      _runRandomMicroEmote();
      _scheduleNextAutonomousEmote();
    });
  }

  void _runRandomMicroEmote() {
    if (!_shouldAnimateContinuously) return;
    final roll = _rng.nextInt(3);
    setState(() {
      _tiltDirection = _rng.nextBool() ? 1.0 : -1.0;
      if (roll == 0) {
        _emoteKind = _MicroEmoteKind.hopWiggle;
        _temporaryMood = ChibiMood.wave;
        _emoteController.forward(from: 0);
      } else if (roll == 1) {
        _emoteKind = _MicroEmoteKind.curiousTilt;
        _temporaryMood = ChibiMood.shy;
        _emoteController.forward(from: 0);
      } else {
        _emoteKind = _MicroEmoteKind.sparkleBurst;
        _temporaryMood = ChibiMood.wink;
        _burstEmoji = const ['✨', '💚', '💛', '⭐'][_rng.nextInt(4)];
        _emoteController.forward(from: 0);
        _particleController.forward(from: 0);
      }
    });
    _scheduleMoodReset(const Duration(milliseconds: 2200));

    if (widget.onAutonomousQuip != null &&
        widget.chibi.idleQuips.isNotEmpty &&
        _rng.nextDouble() < 0.36) {
      final quip =
          widget.chibi.idleQuips[_rng.nextInt(widget.chibi.idleQuips.length)];
      widget.onAutonomousQuip!(quip);
    }
  }

  void _triggerCelebrationBurst(ChibiCelebrationEvent event) {
    if (!_shouldAnimateContinuously) return;
    setState(() {
      _emoteKind = _MicroEmoteKind.hopWiggle;
      _temporaryMood = ChibiMood.happy;
      _burstEmoji = event.isSnack ? '💖' : event.emoji;
      _emoteController.forward(from: 0);
      _particleController.forward(from: 0);
    });
    _scheduleMoodReset(const Duration(milliseconds: 2600));
  }

  void _scheduleMoodReset(Duration duration) {
    _moodResetTimer?.cancel();
    _moodResetTimer = Timer(duration, () {
      if (!mounted) return;
      setState(() {
        _temporaryMood = null;
      });
    });
  }

  @override
  void dispose() {
    _autonomousTimer?.cancel();
    _moodResetTimer?.cancel();
    _idleController.dispose();
    _emoteController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final auraId = widget.equippedBySlot[ChibiAccessorySlot.aura.name];
    final headId = widget.equippedBySlot[ChibiAccessorySlot.head.name];
    final eyesId = widget.equippedBySlot[ChibiAccessorySlot.eyes.name];
    final itemId = widget.equippedBySlot[ChibiAccessorySlot.companionItem.name];

    final auraAcc = auraId != null ? findAccessoryById(auraId) : null;
    final headAcc = headId != null ? findAccessoryById(headId) : null;
    final eyesAcc = eyesId != null ? findAccessoryById(eyesId) : null;
    final itemAcc = itemId != null ? findAccessoryById(itemId) : null;

    return AnimatedBuilder(
      animation: Listenable.merge([
        _idleController,
        _emoteController,
        _particleController,
      ]),
      builder: (context, _) {
        final phase = _idleController.value * math.pi * 2;
        final idleBob = widget.animate ? math.sin(phase) * (size * 0.036) : 0.0;
        final breathY = widget.animate
            ? 1.0 + math.sin(phase + math.pi * 0.4) * 0.018
            : 1.0;
        final breathX = widget.animate
            ? 1.0 - math.sin(phase + math.pi * 0.4) * 0.009
            : 1.0;

        double emoteJump = 0.0;
        double emoteAngle = 0.0;
        double emoteScaleY = 1.0;
        double emoteScaleX = 1.0;

        final et = _emoteController.value;
        if (et > 0 && et < 1) {
          switch (_emoteKind) {
            case _MicroEmoteKind.hopWiggle:
              // Two soft celebratory bounces + gentle wiggle
              final bounce = (math.sin(et * math.pi * 2)).abs();
              emoteJump = -bounce * (size * 0.11) * (1.0 - et * 0.25);
              emoteAngle = math.sin(et * math.pi * 4) * 0.11 * (1.0 - et);
              final squash = math.sin(et * math.pi * 4) * 0.04 * (1.0 - et);
              emoteScaleY = 1.0 + squash;
              emoteScaleX = 1.0 - squash * 0.5;
            case _MicroEmoteKind.curiousTilt:
              // Smooth ease in -> hold -> ease out head tilt
              final envelope = math.sin(et * math.pi);
              emoteAngle = _tiltDirection * 0.15 * envelope;
            case _MicroEmoteKind.sparkleBurst:
              emoteJump = -math.sin(et * math.pi) * (size * 0.055);
            case _MicroEmoteKind.none:
              break;
          }
        }

        final totalDy = idleBob + emoteJump;
        final shadowScale = (1.0 + (totalDy / (size * 0.6))).clamp(0.75, 1.08);
        final shadowOpacity = (0.18 * shadowScale).clamp(0.08, 0.24);

        return SizedBox(
          width: size,
          height: size * 1.12,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Dynamic oval floor shadow synced to vertical hop height
              Positioned(
                bottom: size * 0.03,
                child: Transform.scale(
                  scale: shadowScale,
                  child: Container(
                    width: size * 0.58,
                    height: size * 0.11,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: Colors.black.withOpacity(shadowOpacity),
                    ),
                  ),
                ),
              ),

              // Aura glow layer behind character
              if (auraAcc != null)
                Positioned(
                  bottom: size * 0.10 - totalDy * 0.4,
                  child: _AuraGlowLayer(
                    size: size * 0.96,
                    phase: phase,
                    color: auraAcc.badgeColor,
                  ),
                ),

              // Main animated character + attached accessories
              Positioned(
                bottom: size * 0.06 - totalDy,
                child: Transform.rotate(
                  angle: emoteAngle,
                  alignment: Alignment.bottomCenter,
                  child: Transform.scale(
                    scaleX: breathX * emoteScaleX,
                    scaleY: breathY * emoteScaleY,
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      width: size * 0.90,
                      height: size * 0.90,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Image.asset(
                            widget.chibi
                                .assetForMood(_temporaryMood ?? widget.mood),
                            width: size * 0.90,
                            height: size * 0.90,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, __, ___) => CircleAvatar(
                              radius: size * 0.36,
                              backgroundColor: widget.chibi.accentColor
                                  .withOpacity(0.18),
                              child: Text(
                                widget.chibi.name.characters.first,
                                style: TextStyle(
                                  fontSize: size * 0.28,
                                  fontWeight: FontWeight.bold,
                                  color: widget.chibi.accentColor,
                                ),
                              ),
                            ),
                          ),

                          // Head accessory (Crown / Headphones)
                          if (headAcc != null)
                            Positioned(
                              top: -size * 0.08 + math.sin(phase + 0.8) * 2.0,
                              child: Transform.rotate(
                                angle: headAcc.id == 'acc_crown' ? -0.10 : 0.0,
                                child: _AccessoryBadge(
                                  emoji: headAcc.emoji,
                                  size: size * 0.28,
                                  color: headAcc.badgeColor,
                                ),
                              ),
                            ),

                          // Eyewear / Style badge
                          if (eyesAcc != null)
                            Positioned(
                              top: size * 0.08,
                              left: -size * 0.06,
                              child: Transform.translate(
                                offset: Offset(0, math.sin(phase + 1.4) * 1.8),
                                child: _AccessoryBadge(
                                  emoji: eyesAcc.emoji,
                                  size: size * 0.24,
                                  color: eyesAcc.badgeColor,
                                ),
                              ),
                            ),

                          // Hand / side companion item (Dumbbells / Shaker)
                          if (itemAcc != null)
                            Positioned(
                              bottom: size * 0.08,
                              right: -size * 0.08,
                              child: Transform.translate(
                                offset: Offset(0, math.cos(phase + 0.6) * 2.5),
                                child: Transform.rotate(
                                  angle: math.sin(phase) * 0.12,
                                  child: _AccessoryBadge(
                                    emoji: itemAcc.emoji,
                                    size: size * 0.26,
                                    color: itemAcc.badgeColor,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Floating celebratory / emote particles
              if (_particleController.value > 0 &&
                  _particleController.value < 1)
                _SparkleParticlesOverlay(
                  progress: _particleController.value,
                  emoji: _burstEmoji,
                  size: size,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AuraGlowLayer extends StatelessWidget {
  final double size;
  final double phase;
  final Color color;

  const _AuraGlowLayer({
    required this.size,
    required this.phase,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pulse = 0.92 + math.sin(phase) * 0.08;
    return Transform.scale(
      scale: pulse,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size * 0.86,
              height: size * 0.86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withOpacity(0.34),
                    color.withOpacity(0.10),
                    color.withOpacity(0.0),
                  ],
                ),
              ),
            ),
            Positioned(
              top: size * 0.08,
              left: size * 0.12 + math.cos(phase) * 3,
              child: Text('✨', style: TextStyle(fontSize: size * 0.14)),
            ),
            Positioned(
              bottom: size * 0.14,
              right: size * 0.08 - math.sin(phase) * 3,
              child: Text('✨', style: TextStyle(fontSize: size * 0.12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessoryBadge extends StatelessWidget {
  final String emoji;
  final double size;
  final Color color;

  const _AccessoryBadge({
    required this.emoji,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.92),
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withOpacity(0.55),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        emoji,
        style: TextStyle(fontSize: size * 0.68, height: 1.0),
      ),
    );
  }
}

class _SparkleParticlesOverlay extends StatelessWidget {
  final double progress;
  final String emoji;
  final double size;

  const _SparkleParticlesOverlay({
    required this.progress,
    required this.emoji,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final rise = progress * (size * 0.52);

    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: size * 0.18 - rise,
                left: size * 0.12 - progress * 8,
                child: Text(emoji, style: TextStyle(fontSize: size * 0.18)),
              ),
              Positioned(
                top: size * 0.08 - rise * 1.15,
                right: size * 0.12 + progress * 10,
                child: Text('✨', style: TextStyle(fontSize: size * 0.16)),
              ),
              Positioned(
                top: size * 0.25 - rise * 0.85,
                child: Text(emoji, style: TextStyle(fontSize: size * 0.14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
