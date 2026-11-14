import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../providers/calls_provider.dart';
import '../../widgets/call_card.dart';

class CallHistoryScreen extends ConsumerStatefulWidget {
  const CallHistoryScreen({super.key});

  @override
  ConsumerState<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends ConsumerState<CallHistoryScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 200) {
      ref.read(callHistoryProvider.notifier).loadMore();
    }
  }

  static const _filters = [
    ('All', ''),
    ('Ended', 'ended'),
    ('Active', 'active'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(callHistoryProvider);

    return Column(
      children: [
        AppBar(title: const Text('Call History')),

        // ── Search bar ────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) =>
                ref.read(callHistoryProvider.notifier).setQuery(v.trim()),
            decoration: InputDecoration(
              hintText: 'Search by name or code…',
              prefixIcon:
                  const Icon(Icons.search, color: AppColors.textSecondary),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        ref.read(callHistoryProvider.notifier).setQuery('');
                      },
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ),
        ),

        // ── Filter chips ──────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: _filters.map((f) {
              final selected = state.statusFilter == f.$2;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(f.$1),
                  selected: selected,
                  onSelected: (_) =>
                      ref.read(callHistoryProvider.notifier).setStatusFilter(f.$2),
                  selectedColor: AppColors.primaryLight,
                  checkmarkColor: AppColors.primary,
                  labelStyle: AppTextStyles.bodySmall.copyWith(
                    color: selected ? AppColors.primary : AppColors.textSecondary,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // ── List ──────────────────────────────────────────────────────
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => ref.read(callHistoryProvider.notifier).fetch(),
            child: Builder(builder: (_) {
              if (state.isLoading) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                );
              }
              if (state.error != null && state.calls.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wifi_off,
                          size: 48, color: AppColors.textSecondary),
                      const SizedBox(height: 12),
                      Text(state.error!,
                          style: AppTextStyles.bodyMedium
                              .copyWith(color: AppColors.textSecondary)),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () =>
                            ref.read(callHistoryProvider.notifier).fetch(),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              if (state.calls.isEmpty) {
                return Center(
                  child: Text(
                    'No call records found',
                    style: AppTextStyles.bodyMedium
                        .copyWith(color: AppColors.textSecondary),
                  ),
                );
              }

              return ListView.builder(
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                itemCount: state.calls.length + (state.isLoadingMore ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == state.calls.length) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: CircularProgressIndicator(
                            color: AppColors.primary, strokeWidth: 2),
                      ),
                    );
                  }
                  return CallCard(call: state.calls[i]);
                },
              );
            }),
          ),
        ),
      ],
    );
  }
}
