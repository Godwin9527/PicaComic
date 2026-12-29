import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pica_comic/components/components.dart';
import 'package:pica_comic/utils/sync_status.dart';
import 'package:pica_comic/utils/translations.dart';

/// 同步步骤列表：带时间戳，错误步骤标红。
class SyncStepList extends StatelessWidget {
  const SyncStepList({
    super.key,
    required this.steps,
    this.maxHeight = 160,
  });

  final List<SyncStep> steps;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) {
      return const SizedBox.shrink();
    }
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        itemCount: steps.length,
        itemBuilder: (context, index) {
          final step = steps[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${formatClock(step.time)}  ${step.message}',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: step.isError
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 同步结果详情：摘要、元信息、失败原因/建议/技术详情、历史合并统计、步骤明细。
class SyncOutcomeView extends StatelessWidget {
  const SyncOutcomeView({
    super.key,
    required this.outcome,
    this.steps = const [],
    this.showSteps = true,
    this.maxStepHeight = 160,
  });

  final SyncOutcome outcome;
  final List<SyncStep> steps;
  final bool showSteps;
  final double maxStepHeight;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final ok = outcome.success;
    final resultColor = ok
        ? (outcome.skipped ? colorScheme.tertiary : Colors.green.shade600)
        : colorScheme.error;
    final meta = <String>[
      formatSyncTime(outcome.finishedAt),
      '耗时 ${formatSyncDuration(outcome.elapsed)}',
      if (outcome.version != null) '版本 v${outcome.version}',
      if (outcome.sizeBytes != null) formatSyncBytes(outcome.sizeBytes!),
    ].join(' · ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              ok
                  ? (outcome.skipped
                      ? Icons.info_outline
                      : Icons.check_circle_outline)
                  : Icons.error_outline,
              color: resultColor,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                outcome.summary,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ok ? null : colorScheme.error,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          meta,
          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
        ),
        if (outcome.stage != null && !ok) ...[
          const SizedBox(height: 6),
          Text(
            '失败阶段：${outcome.stage}',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          ),
        ],
        if (outcome.httpStatus != null) ...[
          const SizedBox(height: 4),
          Text(
            'HTTP 状态：${outcome.httpStatus}',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          ),
        ],
        if (outcome.reason != null && outcome.reason!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '原因：${outcome.reason}',
            style: TextStyle(
              fontSize: 13,
              color: ok ? colorScheme.onSurface : colorScheme.error,
            ),
          ),
        ],
        if (outcome.suggestion != null && outcome.suggestion!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '建议：${outcome.suggestion}',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          ),
        ],
        if (outcome.detail != null && outcome.detail!.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(
            '技术详情：${outcome.detail}',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              fontFamily: 'monospace',
            ),
          ),
        ],
        if (outcome.historyAdded != null ||
            outcome.historyUpdated != null ||
            outcome.historySkipped != null) ...[
          const SizedBox(height: 6),
          Text(
            '历史记录合并：新增 ${outcome.historyAdded ?? 0}，更新 ${outcome.historyUpdated ?? 0}，未变化 ${outcome.historySkipped ?? 0}',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          ),
        ],
        if (showSteps && steps.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '同步步骤（${steps.length}）',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          SyncStepList(steps: steps, maxHeight: maxStepHeight),
        ],
      ],
    );
  }
}

class SyncProgressDialogController {
  bool hidden = false;
  bool closed = false;
  void Function()? _closeRoute;

  void close() {
    if (closed) {
      return;
    }
    closed = true;
    _closeRoute?.call();
  }
}

/// 启动自动同步时显示的进度/结果弹窗。
///
/// 运行中实时显示当前步骤（可点「隐藏」后台继续）；完成后保留结果与步骤明细，
/// 由用户点「确定」关闭。
SyncProgressDialogController showSyncProgressDialog(BuildContext context) {
  final controller = SyncProgressDialogController();
  final route = DialogRoute(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return ValueListenableBuilder<SyncSnapshot>(
        valueListenable: SyncStatus.instance.notifier,
        builder: (ctx, snap, _) {
          final running = snap.running;
          final outcome = snap.outcome;
          final steps = snap.steps;
          final title = running
              ? (snap.operation == SyncOperation.upload
                  ? '上传数据中'.tl
                  : '同步数据中'.tl)
              : '同步结果'.tl;
          return ContentDialog(
            title: title,
            dismissible: false,
            content: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (running) ...[
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            steps.isNotEmpty
                                ? steps.last.message
                                : '正在准备…'.tl,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (steps.isNotEmpty)
                      SyncStepList(steps: steps, maxHeight: 180),
                  ] else if (outcome != null)
                    SyncOutcomeView(
                      outcome: outcome,
                      steps: steps,
                      maxStepHeight: 180,
                    )
                  else
                    Text('正在准备…'.tl),
                ],
              ),
            ),
            actions: running
                ? [
                    TextButton(
                      onPressed: () {
                        controller.hidden = true;
                        Navigator.of(ctx).pop();
                      },
                      child: Text('隐藏'.tl),
                    ),
                  ]
                : [
                    TextButton(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(
                            text: outcome?.toReport(steps) ?? ''));
                        showToast(message: '已复制'.tl);
                      },
                      child: Text('复制详情'.tl),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text('确定'.tl),
                    ),
                  ],
          );
        },
      );
    },
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  navigator.push(route).then((_) => controller.closed = true);
  controller._closeRoute = () {
    try {
      navigator.removeRoute(route);
    } catch (_) {}
  };
  return controller;
}

/// 手动同步完成后的结果弹窗。
Future<void> showSyncResultDialog(
    BuildContext context, SyncOutcome outcome) async {
  final steps = SyncStatus.instance.notifier.value.steps;
  final route = DialogRoute(
    context: context,
    builder: (ctx) {
      return ContentDialog(
        title: outcome.success
            ? (outcome.skipped ? '同步结果'.tl : '同步成功'.tl)
            : '同步失败'.tl,
        content: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SyncOutcomeView(outcome: outcome, steps: steps),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(
                  ClipboardData(text: outcome.toReport(steps)));
              showToast(message: '已复制'.tl);
            },
            child: Text('复制详情'.tl),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('关闭'.tl),
          ),
        ],
      );
    },
  );
  await Navigator.of(context, rootNavigator: true).push(route);
}
