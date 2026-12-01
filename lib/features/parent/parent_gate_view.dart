import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/device_profile.dart';
import '../../core/tv/tv_tappable.dart';
import '../../domain/models/app_language.dart';
import 'parent_components.dart';
import 'parent_text.dart';

/// A multiplication question (a two-digit number times a single digit) that keeps young children
/// out of the Parent Zone, as Apple's Kids Category asks. A new question is made for every attempt;
/// only the two numbers are kept.
class ParentGateChallenge {
  const ParentGateChallenge(this.lhs, this.rhs);
  final int lhs, rhs;

  /// 12–19 times 3–9: answers from 36 to 171.
  static ParentGateChallenge random([math.Random? r]) {
    final g = r ?? math.Random();
    return ParentGateChallenge(12 + g.nextInt(8), 3 + g.nextInt(7));
  }

  int get answer => lhs * rhs;

  bool accepts(String input) => int.tryParse(input.trim()) == answer;

  @override
  bool operator ==(Object other) => other is ParentGateChallenge && other.lhs == lhs && other.rhs == rhs;
  @override
  int get hashCode => Object.hash(lhs, rhs);
}

/// Temporary parent access. It lives only while the Parent Zone is open, is cleared on exit, and
/// locks again if the app spends too long in the background.
class ParentSession extends ChangeNotifier {
  static const backgroundTimeout = Duration(seconds: 120);

  bool isUnlocked = false;
  DateTime? _backgroundedAt;

  void unlock() {
    isUnlocked = true;
    _backgroundedAt = null;
    notifyListeners();
  }

  void lock() {
    isUnlocked = false;
    _backgroundedAt = null;
    notifyListeners();
  }

  void appDidLeaveForeground([DateTime? at]) {
    if (!isUnlocked || _backgroundedAt != null) return;
    _backgroundedAt = at ?? DateTime.now();
  }

  void appDidBecomeActive([DateTime? at]) {
    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null) return;
    if ((at ?? DateTime.now()).difference(since) >= backgroundTimeout) lock();
  }
}

/// Asks a simple addition question before opening the Parent Zone.
class ParentGateView extends StatefulWidget {
  const ParentGateView({super.key, required this.onSuccess, required this.onClose});
  final VoidCallback onSuccess;
  final VoidCallback onClose;

  @override
  State<ParentGateView> createState() => _ParentGateViewState();
}

class _ParentGateViewState extends State<ParentGateView> {
  var _challenge = ParentGateChallenge.random();
  final _answer = TextEditingController();
  final _focus = FocusNode();
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _answer.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _answer.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _answer.text.trim();
    if (text.isEmpty) return;
    if (_challenge.accepts(text)) {
      _answer.clear();
      widget.onSuccess();
    } else {
      _focus.unfocus();
      setState(() => _wrong = true);
      final language = context.read<AppState>().language;
      SemanticsService.sendAnnouncement(
          View.of(context), ParentText.notQuiteRight.resolve(language), Directionality.of(context));
    }
  }

  void _newQuestion() {
    var next = ParentGateChallenge.random();
    while (next == _challenge) {
      next = ParentGateChallenge.random();
    }
    setState(() {
      _challenge = next;
      _answer.clear();
      _wrong = false;
    });
    _focus.requestFocus();
  }

  /// TV number pad: a digit, or −1 to delete.
  void _press(int digit) {
    final text = _answer.text;
    if (digit < 0) {
      if (text.isNotEmpty) _answer.text = text.substring(0, text.length - 1);
    } else if (text.length < 3) {
      _answer.text = '$text$digit';
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final theme = Theme.of(context);
    // On a TV the system keyboard would cover the question, so the gate has its own number pad.
    if (DeviceProfile.of(context).isTv) return _tvLayout(language, theme);
    return Scaffold(
      backgroundColor: parentBackground(context),
      appBar: AppBar(
        backgroundColor: parentBackground(context),
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: widget.onClose, child: Text(ParentText.close.resolve(language)))],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(children: [
              Semantics(
                header: true,
                child: Column(children: [
                  Icon(Icons.shield_outlined, size: 44, color: theme.colorScheme.primary),
                  const SizedBox(height: 8),
                  Text(ParentText.parentZone.resolve(language),
                      textAlign: TextAlign.center, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  Text(ParentText.forParents.resolve(language),
                      textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: secondaryText(context))),
                ]),
              ),
              const SizedBox(height: 24),
              if (_wrong) ...[
                Text(ParentText.notQuiteRight.resolve(language), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(onPressed: _newQuestion, child: Text(ParentText.tryAgain.resolve(language))),
                ),
              ] else ...[
                Text(ParentText.pleaseSolve.resolve(language), style: theme.textTheme.titleMedium),
                const SizedBox(height: 16),
                Semantics(
                  label: ParentText.gateQuestion(_challenge.lhs, _challenge.rhs).resolve(language),
                  excludeSemantics: true,
                  child: Text('${_challenge.lhs} × ${_challenge.rhs} = ?',
                      style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _answer,
                  focusNode: _focus,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: ParentText.answer.resolve(language),
                    filled: true,
                    fillColor: parentCardColor(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: _answer.text.trim().isEmpty ? null : _submit,
                    child: Text(ParentText.continueButton.resolve(language)),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tvLayout(AppLanguage language, ThemeData theme) {
    final question = Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.shield_outlined, size: 44, color: theme.colorScheme.primary),
      const SizedBox(height: 8),
      Text(ParentText.parentZone.resolve(language),
          textAlign: TextAlign.center, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
      Text(ParentText.forParents.resolve(language),
          textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: secondaryText(context))),
      const SizedBox(height: 28),
      if (_wrong) ...[
        Text(ParentText.notQuiteRight.resolve(language), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        const SizedBox(height: 16),
        OutlinedButton(autofocus: true, onPressed: _newQuestion, child: Text(ParentText.tryAgain.resolve(language))),
      ] else ...[
        Text(ParentText.pleaseSolve.resolve(language), style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Semantics(
          label: ParentText.gateQuestion(_challenge.lhs, _challenge.rhs).resolve(language),
          excludeSemantics: true,
          child: Text('${_challenge.lhs} × ${_challenge.rhs} = ?',
              style: theme.textTheme.displaySmall
                  ?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        const SizedBox(height: 16),
        Container(
          width: 220,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: parentCardColor(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.primary),
          ),
          child: Text(
            _answer.text.isEmpty ? ParentText.answer.resolve(language) : _answer.text,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall
                ?.copyWith(color: _answer.text.isEmpty ? secondaryText(context) : null),
          ),
        ),
      ],
    ]);

    Widget key(String label, VoidCallback? onTap, {bool first = false, Color? color}) => Padding(
          padding: const EdgeInsets.all(6),
          child: TvTappable(
            onTap: onTap,
            autofocus: first,
            radius: 14,
            child: Container(
              width: 84,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: onTap == null ? parentCardColor(context).withValues(alpha: 0.4) : (color ?? parentCardColor(context)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(label, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
        );
    final canSubmit = _answer.text.trim().isNotEmpty;
    final pad = Column(mainAxisSize: MainAxisSize.min, children: [
      for (final row in const [
        [1, 2, 3],
        [4, 5, 6],
        [7, 8, 9],
      ])
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final d in row) key('$d', () => _press(d), first: d == 1),
        ]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        key('⌫', () => _press(-1)),
        key('0', () => _press(0)),
        key('✓', canSubmit ? _submit : null, color: theme.colorScheme.primaryContainer),
      ]),
    ]);

    return Scaffold(
      backgroundColor: parentBackground(context),
      appBar: AppBar(
        backgroundColor: parentBackground(context),
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: widget.onClose, child: Text(ParentText.close.resolve(language)))],
      ),
      body: Center(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: question),
          if (!_wrong) ...[const SizedBox(width: 64), pad],
        ]),
      ),
    );
  }
}
