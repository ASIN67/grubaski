import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../data/chibi_catalog.dart';
import '../models/chibi_models.dart';
import '../providers/chibi_provider.dart';
import '../utils/app_colors.dart';
import '../widgets/chibi_avatar_sprite.dart';
import 'chibi_chat_sheet.dart';

/// Full-screen store and wardrobe for Chibi companions, pets, accessories, snacks,
/// and coin reward rules & transaction history.
class ChibiShopScreen extends ConsumerWidget {
  const ChibiShopScreen({super.key});

  void _showSecretCodeDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _SecretCodeDialog(
        onRedeem: (code) =>
            ref.read(chibiProvider.notifier).redeemSecretCode(code),
        onSuccess: (companion, alreadyUnlocked) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.primaryGreenDark,
              content: Text(
                alreadyUnlocked
                    ? 'Ustawiono ${companion.name} jako aktywnego pomocnika!'
                    : '💖 Odblokowano sekretną postać: ${companion.name}!',
              ),
            ),
          );
        },
      ),
    );
  }

  void _showRulesAndHistoryModal(BuildContext context, ChibiWalletState state) {
    final theme = Theme.of(context);
    final fmt = DateFormat('dd.MM HH:mm');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.78,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('🪙', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Text(
                    'Zasady i historia monet',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withOpacity(0.35),
                  ),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Jak zdobywać monety (raz dziennie po przekroczeniu zdrowego minimum):',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    SizedBox(height: 6),
                    Text('• Cel kalorii (min. 85–90% celu): +20 🪙',
                        style: TextStyle(fontSize: 12)),
                    Text('• Cel makro (min. 90% białka i zbilansowane W/T): +25 🪙',
                        style: TextStyle(fontSize: 12)),
                    Text('• Bonus „Perfekcyjny Dzień” (oba razem): +15 🪙',
                        style: TextStyle(fontSize: 12)),
                    Text('• Cel nawodnienia (100% wody): +10 🪙',
                        style: TextStyle(fontSize: 12)),
                    Text('• Progi passy: 3 dni (+30), 7 (+80), 14 (+180), 30 (+400 🪙)',
                        style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Ostatnie transakcje',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: state.history.isEmpty
                    ? Center(
                        child: Text(
                          'Brak jeszcze zapisanych transakcji.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: state.history.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final tx = state.history[idx];
                          final isPositive = tx.amount >= 0;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(tx.reason,
                                style: const TextStyle(fontSize: 13)),
                            subtitle: Text(fmt.format(tx.timestamp),
                                style: const TextStyle(fontSize: 11)),
                            trailing: Text(
                              '${isPositive ? '+' : ''}${tx.amount} 🪙',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isPositive
                                    ? AppColors.primaryGreenDark
                                    : AppColors.warning,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onTapCompanion(
    BuildContext context,
    WidgetRef ref,
    ChibiCompanion chibi,
    ChibiWalletState state,
  ) async {
    final unlocked = state.unlockedChibiIds.contains(chibi.id);
    if (unlocked) {
      await ref.read(chibiProvider.notifier).selectChibi(chibi.id);
      return;
    }
    final success = await ref.read(chibiProvider.notifier).buyChibi(chibi.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            success ? AppColors.primaryGreenDark : AppColors.warning,
        content: Text(
          success
              ? 'Odblokowano i ustawiono pomocnika: ${chibi.name}!'
              : 'Za mało monet! Potrzebujesz ${chibi.priceCoins} 🪙 (masz ${state.coins} 🪙).',
        ),
      ),
    );
  }

  Future<void> _onTapAccessory(
    BuildContext context,
    WidgetRef ref,
    ChibiAccessory accessory,
    ChibiWalletState state,
  ) async {
    final notifier = ref.read(chibiProvider.notifier);
    if (!accessory.isConsumableSnack &&
        state.ownedAccessoryIds.contains(accessory.id)) {
      await notifier.toggleEquipAccessory(accessory.id);
      return;
    }

    final ok = await notifier.buyOrUseAccessory(accessory.id);
    if (!context.mounted) return;
    final activeName = findChibiById(state.activeChibiId).name;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ok ? AppColors.primaryGreenDark : AppColors.warning,
        content: Text(
          ok
              ? (accessory.isConsumableSnack
                  ? '${accessory.emoji} Podarowano ${accessory.name} dla $activeName!'
                  : '${accessory.emoji} Kupiono i założono: ${accessory.name}!')
              : 'Brakuje monet (${accessory.priceCoins} 🪙). Zbijaj makro i passę!',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final state = ref.watch(chibiProvider);
    final activeChibi = findChibiById(state.activeChibiId);

    final characters = chibiCatalog
        .where((c) =>
            c.category == ChibiCategory.character &&
            (!c.isSecret || state.unlockedChibiIds.contains(c.id)))
        .toList();
    final pets =
        chibiCatalog.where((c) => c.category == ChibiCategory.pet).toList();
    final wearables =
        chibiAccessoriesCatalog.where((a) => !a.isConsumableSnack).toList();
    final snacks =
        chibiAccessoriesCatalog.where((a) => a.isConsumableSnack).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sklep Pomocników Chibi'),
          actions: [
            TextButton.icon(
              key: const Key('secret_code_button'),
              onPressed: () => _showSecretCodeDialog(context, ref),
              icon: const Icon(Icons.vpn_key_rounded, size: 18),
              label: const Text('Kod'),
            ),
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withOpacity(0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withOpacity(0.45),
                ),
              ),
              child: Text(
                '🪙 ${state.coins}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            // Active companion hero showcase
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    activeChibi.accentColor.withOpacity(0.18),
                    theme.colorScheme.surfaceContainerHighest
                        .withOpacity(0.45),
                  ],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: activeChibi.accentColor.withOpacity(0.35),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ChibiAvatarSprite(
                        chibi: activeChibi,
                        equippedBySlot: state.equippedBySlot,
                        size: 96,
                        enableAutonomousEmotes: true,
                        celebration: state.lastCelebration,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeChibi.name,
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              activeChibi.roleTitle,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: activeChibi.accentColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              activeChibi.personalitySummary,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Switch.adaptive(
                              value: state.isFloatingVisible,
                              onChanged: (v) => ref
                                  .read(chibiProvider.notifier)
                                  .setFloatingVisible(v),
                            ),
                            const Flexible(
                              child: Text(
                                'Pływający na ekranie',
                                style: TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _showRulesAndHistoryModal(context, state),
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: const Text('Zasady / Historia',
                            style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 4),
                      FilledButton.tonalIcon(
                        onPressed: () => ChibiChatSheet.show(context),
                        icon: const Icon(Icons.chat_bubble_outline_rounded,
                            size: 16),
                        label: const Text('Czat', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            TabBar(
              tabs: [
                Tab(text: 'Postacie (${characters.length})'),
                Tab(text: 'Zwierzaki (${pets.length})'),
                Tab(text: 'Dodatki (${chibiAccessoriesCatalog.length})'),
              ],
            ),

            Expanded(
              child: TabBarView(
                children: [
                  _CompanionListView(
                    items: characters,
                    state: state,
                    isDark: isDark,
                    onTapAction: (c) =>
                        _onTapCompanion(context, ref, c, state),
                  ),
                  _CompanionListView(
                    items: pets,
                    state: state,
                    isDark: isDark,
                    onTapAction: (c) =>
                        _onTapCompanion(context, ref, c, state),
                  ),
                  _AccessoriesListView(
                    wearables: wearables,
                    snacks: snacks,
                    state: state,
                    isDark: isDark,
                    onTapAccessory: (acc) =>
                        _onTapAccessory(context, ref, acc, state),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompanionListView extends StatelessWidget {
  final List<ChibiCompanion> items;
  final ChibiWalletState state;
  final bool isDark;
  final ValueChanged<ChibiCompanion> onTapAction;

  const _CompanionListView({
    required this.items,
    required this.state,
    required this.isDark,
    required this.onTapAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, idx) {
        final c = items[idx];
        final isUnlocked = state.unlockedChibiIds.contains(c.id);
        final isActive = state.activeChibiId == c.id;
        final canAfford = state.coins >= c.priceCoins;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : AppColors.lightCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isActive
                  ? c.accentColor
                  : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
              width: isActive ? 2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ChibiAvatarSprite(
                chibi: c,
                size: 74,
                animate: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          c.name,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (c.isSecret)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE11D48).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Sekret',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFE11D48),
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.accentColor.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            c.roleTitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: c.accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.personalitySummary,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '„${c.sampleQuote}”',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: isActive
                          ? FilledButton.icon(
                              onPressed: null,
                              icon: const Icon(Icons.check_circle_rounded,
                                  size: 16),
                              label: const Text('Aktywny'),
                            )
                          : isUnlocked
                              ? OutlinedButton(
                                  onPressed: () => onTapAction(c),
                                  child: const Text('Wybierz'),
                                )
                              : FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: canAfford
                                        ? c.accentColor
                                        : Colors.grey.shade600,
                                  ),
                                  onPressed: () => onTapAction(c),
                                  icon: const Text('🪙'),
                                  label: Text('Kup za ${c.priceCoins}'),
                                ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AccessoriesListView extends StatelessWidget {
  final List<ChibiAccessory> wearables;
  final List<ChibiAccessory> snacks;
  final ChibiWalletState state;
  final bool isDark;
  final ValueChanged<ChibiAccessory> onTapAccessory;

  const _AccessoriesListView({
    required this.wearables,
    required this.snacks,
    required this.state,
    required this.isDark,
    required this.onTapAccessory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          'Akcesoria ubieralne (widoczne na Chibi)',
          style:
              theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        for (final acc in wearables)
          _buildAccessoryTile(context, acc),
        const SizedBox(height: 18),
        Text(
          'Smakołyki Fit (jednorazowa nagroda dla Chibi)',
          style:
              theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        for (final snack in snacks)
          _buildAccessoryTile(context, snack),
      ],
    );
  }

  Widget _buildAccessoryTile(BuildContext context, ChibiAccessory acc) {
    final owned = state.ownedAccessoryIds.contains(acc.id);
    final equipped = acc.slot != null &&
        state.equippedBySlot[acc.slot!.name] == acc.id;
    final canAfford = state.coins >= acc.priceCoins;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: equipped
              ? acc.badgeColor
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
          width: equipped ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: acc.badgeColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(acc.emoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  acc.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14),
                ),
                Text(
                  acc.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!acc.isConsumableSnack && owned)
            equipped
                ? FilledButton.tonal(
                    onPressed: () => onTapAccessory(acc),
                    child: const Text('Założone'),
                  )
                : OutlinedButton(
                    onPressed: () => onTapAccessory(acc),
                    child: const Text('Załóż'),
                  )
          else
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor:
                    canAfford ? acc.badgeColor : Colors.grey.shade600,
              ),
              onPressed: () => onTapAccessory(acc),
              child: Text(
                acc.isConsumableSnack
                    ? 'Podaruj (${acc.priceCoins} 🪙)'
                    : 'Kup (${acc.priceCoins} 🪙)',
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _SecretCodeDialog extends StatefulWidget {
  final Future<({bool valid, bool alreadyUnlocked, ChibiCompanion? companion})>
      Function(String code) onRedeem;
  final void Function(ChibiCompanion companion, bool alreadyUnlocked) onSuccess;

  const _SecretCodeDialog({
    required this.onRedeem,
    required this.onSuccess,
  });

  @override
  State<_SecretCodeDialog> createState() => _SecretCodeDialogState();
}

class _SecretCodeDialogState extends State<_SecretCodeDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final res = await widget.onRedeem(_controller.text);
    if (!mounted) return;
    if (!res.valid) {
      setState(() {
        _isSubmitting = false;
        _errorText = 'Nieprawidłowy kod — spróbuj ponownie.';
      });
      return;
    }
    Navigator.of(context).pop();
    if (res.companion != null) {
      widget.onSuccess(res.companion!, res.alreadyUnlocked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.vpn_key_rounded, color: Color(0xFFE11D48)),
          SizedBox(width: 8),
          Text('Sekretny kod'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Wpisz specjalny kod, aby odblokować ukrytego pomocnika Chibi:',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Kod dostępu',
              hintText: 'Wpisz kod...',
              errorText: _errorText,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Anuluj'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
          ),
          onPressed: _isSubmitting ? null : _submit,
          icon: const Icon(Icons.lock_open_rounded, size: 17),
          label: const Text('Odblokuj'),
        ),
      ],
    );
  }
}
