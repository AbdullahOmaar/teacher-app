import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mister/core/config/feature_flags.dart';
import 'package:mister/core/data/providers.dart';
import 'package:mister/core/platform/platform_checks.dart';
import 'package:mister/core/theme/app_colors.dart';
import 'package:mister/core/widgets/app_button.dart';
import 'package:mister/core/widgets/page_tool_bar.dart';
import 'package:mister/features/push/data/push_messaging_gateway.dart';
import 'package:mister/features/push/data/push_token_repository.dart';
import 'package:mister/l10n/app_localizations.dart';

/// حالة اشتراك الجهاز — مرآة `BrowserPushState` في الويب
/// (`lib/push.ts` + `PushNotificationsCard`): تحميل/غير مدعوم/
/// غير مضبوط/مرفوض/مشترك/غير مشترك/خطأ قراءة.
enum PushSubscriptionState {
  loading,
  unsupported,
  unconfigured,
  denied,
  subscribed,
  notSubscribed,
  error,
}

/// قسم اشتراك إشعارات Push في الإعدادات — مرآة قسم الاشتراك في
/// بطاقة الويب (`/settings/push`) حرفيًا: لا طلب إذن تلقائي أبدًا،
/// التفعيل بضغطة صريحة فقط، وخطأ قراءة الحالة حالة خطأ صريحة
/// بإعادة محاولة لا «غير مشترك» مضللة (PAT-2 في الويب).
///
/// بوابة التفعيل محكومة بعلم [FeatureFlags.pushNotifications]:
/// مطفأ (الحال اليوم — مشروع Firebase وسرّ الخادم خطوة مالك) =
/// حالة «غير مضبوط» المصممة الصادقة بصفر نداءات بوابة/ريبو،
/// لا ادعاء اشتراك حي ولا خطأ خام. عند التفعيل يعمل القسم على
/// البوابة والريبو القائمين (F3-T13) بلا تغيير.
class PushSubscriptionSection extends ConsumerStatefulWidget {
  const PushSubscriptionSection({
    this.gateway,
    this.repository,
    this.enabled,
    this.supportedPlatform,
    super.key,
  });

  /// حقن اختباري — الافتراضي من البروفايدرز.
  final PushMessagingGateway? gateway;
  final PushTokenRepository? repository;

  /// حقن اختباري لعلم التفعيل — الافتراضي العلم المركزي.
  final bool? enabled;

  /// حقن اختباري لدعم المنصة — الافتراضي أندرويد/iOS.
  final bool? supportedPlatform;

  @override
  ConsumerState<PushSubscriptionSection> createState() =>
      _PushSubscriptionSectionState();
}

class _PushSubscriptionSectionState
    extends ConsumerState<PushSubscriptionSection> {
  PushSubscriptionState _state = PushSubscriptionState.loading;
  String? _msg;
  bool _busy = false;

  bool get _enabled => widget.enabled ?? FeatureFlags.pushNotifications;

  PushMessagingGateway get _gateway =>
      widget.gateway ?? ref.read(pushMessagingGatewayProvider);

  PushTokenRepository get _repository =>
      widget.repository ?? ref.read(pushTokenRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (!_enabled) {
      // نائم مصمم: لا نداء بوابة ولا ريبو أصلًا.
      setState(() => _state = PushSubscriptionState.unconfigured);
      return;
    }
    if (!(widget.supportedPlatform ?? (isAndroid || isIOS))) {
      setState(() => _state = PushSubscriptionState.unsupported);
      return;
    }
    try {
      final token = await _gateway.currentToken();
      if (!mounted) return;
      setState(
        () => _state = token != null && token.isNotEmpty
            ? PushSubscriptionState.subscribed
            : PushSubscriptionState.notSubscribed,
      );
    } catch (_) {
      // خطأ قراءة الحالة ليس «غير مشترك» — مرآة الويب (PAT-2).
      if (!mounted) return;
      setState(() => _state = PushSubscriptionState.error);
    }
  }

  Future<void> _subscribe() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final granted = await _gateway.requestPermission();
      if (!mounted) return;
      if (!granted) {
        setState(() => _state = PushSubscriptionState.denied);
        return;
      }
      final registered = await _repository.registerCurrentDevice();
      if (!mounted) return;
      if (!registered) {
        setState(() => _msg = l10n.settings_push_subscribe_failed);
        return;
      }
      setState(() {
        _state = PushSubscriptionState.subscribed;
        _msg = l10n.settings_push_enabled_msg;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _msg = l10n.settings_push_subscribe_failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unsubscribe() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await _repository.unregisterCurrentDevice();
      if (!mounted) return;
      setState(() {
        _state = PushSubscriptionState.notSubscribed;
        _msg = l10n.settings_push_disabled_msg;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _msg = l10n.settings_push_unsubscribe_failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _softNote(String text) {
    final colors = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageToolBar(title: l10n.settings_push_title),
        const SizedBox(height: 8),
        Text(
          l10n.settings_push_intro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        switch (_state) {
          PushSubscriptionState.loading => Text(
            l10n.settings_push_checking,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          PushSubscriptionState.unsupported => _softNote(
            l10n.settings_push_unsupported,
          ),
          PushSubscriptionState.unconfigured => _softNote(
            l10n.settings_push_unconfigured,
          ),
          PushSubscriptionState.denied => _softNote(
            l10n.settings_push_denied,
          ),
          PushSubscriptionState.subscribed => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.okSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: colors.okText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.settings_push_enabled_banner,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.okText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: _busy
                    ? l10n.settings_push_stopping
                    : l10n.settings_push_stop,
                variant: AppButtonVariant.ghost,
                full: true,
                onPressed: _busy ? null : _unsubscribe,
              ),
            ],
          ),
          PushSubscriptionState.error => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settings_push_error_body,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              AppButton(
                label: l10n.common_retry,
                variant: AppButtonVariant.soft,
                onPressed: _busy ? null : _refresh,
              ),
            ],
          ),
          PushSubscriptionState.notSubscribed => AppButton(
            label: _busy
                ? l10n.settings_push_starting
                : l10n.settings_push_start,
            full: true,
            onPressed: _busy ? null : _subscribe,
          ),
        },
        if (_msg != null) ...[
          const SizedBox(height: 12),
          _softNote(_msg!),
        ],
      ],
    );
  }
}
