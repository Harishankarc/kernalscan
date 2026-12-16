import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme/ks_theme.dart';
import '../../../core/widgets/ks_components.dart';
import '../../result/result_sheet.dart';
import '../domain/qr_content.dart';
import 'qr_view.dart';

/// Create a QR code on this iPhone and share it as an image.
/// Nothing typed here is saved.
class GeneratorScreen extends StatefulWidget {
  const GeneratorScreen({super.key});

  @override
  State<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends State<GeneratorScreen> {
  QrKind _kind = QrKind.text;
  final _primary = TextEditingController();
  final _password = TextEditingController();
  WifiSecurity _security = WifiSecurity.wpa;
  bool _hidden = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _primary.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _payload => switch (_kind) {
    QrKind.text || QrKind.link => _primary.text,
    QrKind.wifi => buildWifiPayload(
      ssid: _primary.text,
      password: _password.text,
      security: _security,
      hidden: _hidden,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final p = KsPalette.of(context);
    final error = validateQrInput(
      _kind,
      _primary.text,
      password: _password.text,
    );
    final qr = error == null ? encodeQr(_payload) : null;

    return CustomScrollView(
      slivers: [
        CupertinoSliverNavigationBar(
          largeTitle: const Text('Create'),
          backgroundColor: p.background.withValues(alpha: 0.92),
          border: null,
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            KsSpace.m,
            KsSpace.s,
            KsSpace.m,
            140,
          ),
          sliver: SliverList.list(
            children: [
              CupertinoSlidingSegmentedControl<QrKind>(
                groupValue: _kind,
                onValueChanged: (k) => setState(() {
                  _kind = k ?? _kind;
                  _primary.clear();
                  _password.clear();
                }),
                children: const {
                  QrKind.text: _Seg('Text'),
                  QrKind.link: _Seg('Link'),
                  QrKind.wifi: _Seg('Wi-Fi'),
                },
              ),
              const SizedBox(height: KsSpace.m),
              _Field(
                label: switch (_kind) {
                  QrKind.text => 'Text',
                  QrKind.link => 'Web address',
                  QrKind.wifi => 'Network name (SSID)',
                },
                child: CupertinoTextField(
                  controller: _primary,
                  placeholder: switch (_kind) {
                    QrKind.text => 'Any text, a code or a note',
                    QrKind.link => 'https://example.com/',
                    QrKind.wifi => 'Network name',
                  },
                  keyboardType: _kind == QrKind.link
                      ? TextInputType.url
                      : TextInputType.multiline,
                  autocorrect: _kind == QrKind.text,
                  maxLines: _kind == QrKind.text ? 4 : 1,
                  minLines: 1,
                  padding: const EdgeInsets.all(14),
                  style: TextStyle(color: p.text),
                  decoration: _boxDecoration(p),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_kind == QrKind.wifi) ...[
                const SizedBox(height: KsSpace.m),
                _Field(
                  label: 'Security',
                  child: CupertinoSlidingSegmentedControl<WifiSecurity>(
                    groupValue: _security,
                    onValueChanged: (v) =>
                        setState(() => _security = v ?? _security),
                    children: {
                      for (final s in WifiSecurity.values) s: _Seg(s.label),
                    },
                  ),
                ),
                if (_security != WifiSecurity.none) ...[
                  const SizedBox(height: KsSpace.m),
                  _Field(
                    label: 'Password',
                    child: CupertinoTextField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      padding: const EdgeInsets.all(14),
                      style: TextStyle(color: p.text),
                      decoration: _boxDecoration(p),
                      suffix: CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(KsSpace.touch, KsSpace.touch),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        child: Text(_showPassword ? 'Hide' : 'Show'),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
                MergeSemantics(
                  child: CupertinoListTile(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    title: Text(
                      'Hidden network',
                      style: TextStyle(color: p.text),
                    ),
                    trailing: CupertinoSwitch(
                      value: _hidden,
                      activeTrackColor: p.accentFill,
                      onChanged: (v) => setState(() => _hidden = v),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: KsSpace.l),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: qr == null
                      ? AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: p.separator),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(KsSpace.l),
                            alignment: Alignment.center,
                            child: Text(
                              _primary.text.isEmpty
                                  ? 'Your QR code appears here'
                                  : (error ?? 'This content can’t be encoded.'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: p.mutedText),
                            ),
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: QrView(
                            qr: qr,
                            semanticLabel: 'Generated QR code',
                          ),
                        ),
                ),
              ),
              const SizedBox(height: KsSpace.l),
              Builder(
                builder: (ctx) => PrimaryButton(
                  label: 'Share QR image',
                  icon: CupertinoIcons.square_arrow_up,
                  onPressed: qr == null ? null : () => shareQrImage(ctx, qr),
                ),
              ),
              const SizedBox(height: KsSpace.s),
              SecondaryButton(
                label: 'Copy content',
                icon: CupertinoIcons.doc_on_doc,
                onPressed: qr == null
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: _payload));
                        if (!context.mounted) return;
                        AppScope.read(context).haptics.selection();
                        showToast(context, 'Copied');
                      },
              ),
              const SizedBox(height: KsSpace.m),
              Text(
                'Generated on this iPhone. Nothing you type here is saved or sent.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.mutedText, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _boxDecoration(KsPalette p) => BoxDecoration(
    color: p.surface,
    border: Border.all(color: p.separator),
    borderRadius: BorderRadius.circular(12),
  );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(color: KsPalette.of(context).mutedText, fontSize: 13),
      ),
      const SizedBox(height: 6),
      child,
    ],
  );
}

class _Seg extends StatelessWidget {
  const _Seg(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}
