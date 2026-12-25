import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'link_connector.dart';
import 'link_target.dart';

/// Opens a project without scanning a QR code. Type the computer's address, as in
/// Expo Go (`192.168.0.65:8443`), and allow the connection on the computer after
/// checking that it shows the same code. A pairing link, from the terminal, also
/// works, for a computer that cannot be asked.
class EnterLinkScreen extends StatefulWidget {
  const EnterLinkScreen({super.key, this.connector});

  final LinkConnector Function()? connector;

  @override
  State<EnterLinkScreen> createState() => _EnterLinkScreenState();
}

class _EnterLinkScreenState extends State<EnterLinkScreen> {
  final _text = TextEditingController();
  LinkConnector? _connector;
  String? _error;
  String? _code;
  bool _waiting = false;

  @override
  void dispose() {
    _connector?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = data?.text?.trim();
    if (pasted == null || pasted.isEmpty) {
      setState(() => _error = 'The clipboard has no text.');
      return;
    }
    _text.text = pasted;
    setState(() => _error = null);
    await _connect();
  }

  Future<void> _connect() async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Type the address that zapbird start prints.');
      return;
    }
    if (LinkTarget.looksLikeAddress(text) || _plainAddress(text)) {
      await _ask(text);
      return;
    }
    _useTicket(text);
  }

  bool _plainAddress(String text) => LinkTarget.parse(text) != null;

  void _useTicket(String text) {
    try {
      final ticket = PairingLink.decode(text);
      if (!ticket.expiresAt.isAfter(DateTime.now().toUtc())) {
        setState(
          () => _error =
              'This link has expired. Press r in the terminal for a new one.',
        );
        return;
      }
      Navigator.pop(context, ticket);
    } on ContractException {
      setState(() {
        _error =
            'Type an address like 192.168.0.65:8443, or paste the whole '
            'pairing link that starts with zapbird://pair.';
      });
    }
  }

  Future<void> _ask(String text) async {
    final endpoint = LinkTarget.parse(text);
    if (endpoint == null) {
      setState(() {
        _error =
            'That is not an address on your network. Use the one the terminal '
            'prints, like 192.168.0.65:8443.';
      });
      return;
    }
    FocusScope.of(context).unfocus();
    final connector = (widget.connector ?? LinkConnector.new)();
    _connector = connector;
    setState(() {
      _waiting = true;
      _error = null;
      _code = null;
    });
    try {
      final ticket = await connector.connect(
        endpoint,
        onCode: (code) {
          if (mounted) setState(() => _code = code);
        },
      );
      if (mounted) Navigator.pop(context, ticket);
    } on LinkException catch (error) {
      if (!mounted) return;
      setState(() {
        _waiting = false;
        _code = null;
        _error = error.code == 'cancelled' ? null : error.message;
      });
    } finally {
      _connector = null;
    }
  }

  void _cancel() {
    _connector?.cancel();
  }

  static const _mono = TextStyle(
    fontFamily: 'Menlo',
    fontFamilyFallback: ['Courier', 'monospace'],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(scrolledUnderElevation: 0),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
        children: _waiting ? _waitingView(context) : _inputView(context),
      ),
    ),
  );

  List<Widget> _inputView(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant, height: 1.4);
    OutlineInputBorder edge(Color color, [double width = 0]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: width == 0
              ? BorderSide.none
              : BorderSide(color: color, width: width),
        );
    return [
      Text(
        'Open with a link',
        style: theme.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -.6,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'Run zapbird start on your computer and use the address it prints.',
        style: muted,
      ),
      const SizedBox(height: 26),
      TextField(
        controller: _text,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _connect(),
        style: _mono.copyWith(fontSize: 19, color: scheme.onSurface),
        cursorColor: scheme.primary,
        decoration: InputDecoration(
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: .55),
          hintText: '192.168.0.65:8443',
          hintStyle: _mono.copyWith(
            fontSize: 19,
            color: scheme.onSurfaceVariant.withValues(alpha: .6),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          border: edge(Colors.transparent),
          enabledBorder: edge(Colors.transparent),
          focusedBorder: edge(scheme.primary, 1.6),
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: scheme.error,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _error!,
                  style: TextStyle(color: scheme.error, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 22),
      SizedBox(
        height: 54,
        child: FilledButton(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: _connect,
          child: const Text('Connect'),
        ),
      ),
      const SizedBox(height: 6),
      Center(
        child: TextButton.icon(
          onPressed: _paste,
          icon: const Icon(Icons.content_paste_rounded, size: 18),
          label: const Text('Paste and connect'),
        ),
      ),
      const SizedBox(height: 28),
      Text(
        'HOW IT WORKS',
        style: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          letterSpacing: 1,
        ),
      ),
      const SizedBox(height: 14),
      for (final (n, line) in const [
        (1, 'Your computer shows an address when zapbird starts.'),
        (2, 'Enter it here. A code appears on this phone.'),
        (3, 'If the terminal shows the same code, enter it there to allow.'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '$n',
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(child: Text(line, style: muted)),
            ],
          ),
        ),
      const SizedBox(height: 10),
      Text(
        'You can also paste a pairing link from the terminal. It needs no approval.',
        style: muted.copyWith(fontSize: 13),
      ),
    ];
  }

  List<Widget> _waitingView(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      const SizedBox(height: 12),
      if (_code == null) ...[
        Text(
          'Reaching your computer…',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: const LinearProgressIndicator(minHeight: 5),
        ),
      ] else ...[
        Text(
          'On your computer, check that the code is',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 16),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 28),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.primary.withValues(alpha: .35)),
          ),
          child: Text(
            _code!,
            textAlign: TextAlign.center,
            style: _mono.copyWith(
              fontSize: 46,
              fontWeight: FontWeight.w700,
              letterSpacing: 3,
              color: scheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'If it matches the code in the terminal, type this code there and '
          'press Enter. If it does not, type n: someone else may be answering.',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            height: 1.45,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 22),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: const LinearProgressIndicator(minHeight: 5),
        ),
      ],
      const SizedBox(height: 24),
      Center(
        child: TextButton(onPressed: _cancel, child: const Text('Cancel')),
      ),
    ];
  }
}
