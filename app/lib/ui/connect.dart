import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/source.dart';
import 'app.dart';
import 'ink.dart';
import 'life.dart';
import 'pieces.dart';
import 'theme.dart';
import 'widgets.dart';
import 'wax.dart';
import 'penned.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _server = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _withPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      platformChannel.setMethodCallHandler((call) async {
        if (call.method == 'link') await _offer(call.arguments as String);
      });
      platformChannel.invokeMethod<String>('initialLink').then((link) {
        if (link != null) _offer(link);
      });
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Any web page can open such a link: never connect without asking.
  Future<void> _offer(String link) async {
    final server = Uri.tryParse(link)?.queryParameters['server'];
    if (!mounted || server == null) return;
    if (!await confirm(
      context,
      tr('Connect to this server?'),
      tr('{server}\n\nThe photos you import will be sent there.', {
        'server': server,
      }),
      tr('Connect'),
    )) {
      return;
    }
    if (!mounted) return;
    await _run(() => App.read(context).pair(Uri.parse(link)));
  }

  Future<void> _scan() async {
    final app = App.read(context);
    await _run(() async {
      final String? link;
      try {
        link = await platformChannel.invokeMethod<String>('scan');
      } on PlatformException {
        throw ApiException(422, 'not_a_marawder_code');
      }
      if (link != null) await app.pair(Uri.parse(link));
    });
  }

  Future<void> _login() => _run(() async {
    final server = parseAddress(_server.text);
    if (server == null) throw ApiException(200, 'not_marawder');
    await App.read(context).login(server, _email.text.trim(), _password.text);
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scans = Platform.isAndroid;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Terrain(),
          const Dust(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FittedBox(
                          child: Penned(
                            'Marawder',
                            style: text.displayLarge?.copyWith(
                              fontFamily: titleFont,
                              fontSize: 92,
                              height: 1,
                              letterSpacing: -2,
                            ),
                          ),
                        ),
                        const _Walk(),
                        Penned(
                          tr('Sort your photos.\nYour server keeps them safe.'),
                          textAlign: TextAlign.center,
                          style: text.titleLarge?.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 30),
                        Reveal(_withPassword ? _form() : null),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Hue.oxblood,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        if (_withPassword)
                          SealButton(
                            onTap: _busy ? null : _login,
                            emblem: Emblem.key,
                            label: _busy ? tr('Connecting…') : tr('Connect'),
                          )
                        else if (scans)
                          SealButton(
                            onTap: _busy ? null : _scan,
                            emblem: Emblem.scan,
                            label: tr('Scan the QR code'),
                          )
                        else
                          SealButton(
                            onTap: _busy ? null : _unfoldForm,
                            emblem: Emblem.key,
                            label: tr('Use my password'),
                          ),
                        if (scans && !_withPassword)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 4),
                            child: Text(
                              tr(
                                'You will find it on your server, on the "My account" page.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Hue.soft),
                            ),
                          ),
                        const SizedBox(height: 10),
                        if (scans && !_withPassword)
                          TextButton(
                            onPressed: _busy ? null : _unfoldForm,
                            child: Text(tr('Use my password')),
                          ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run(App.read(context).startDemo),
                          child: Text(tr('Try the demo')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _unfoldForm() => setState(() => _withPassword = true);

  Widget _form() => Column(
    spacing: 12,
    children: [
      TextField(
        controller: _server,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: tr('Server address'),
          hintText: 'photos.example.com',
        ),
      ),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.username],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: tr('Email')),
      ),
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: const [AutofillHints.password],
        onSubmitted: (_) => _login(),
        decoration: InputDecoration(labelText: tr('Password')),
      ),
      const SizedBox(height: 4),
    ],
  );
}

/// Someone walks under the name, then the trail stays.
class _Walk extends StatelessWidget {
  const _Walk();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
    child: Once(
      delay: const Duration(milliseconds: 1000),
      duration: const Duration(milliseconds: 2200),
      curve: Curves.linear,
      builder: (_, t) => CustomPaint(
        size: const Size(double.infinity, 40),
        painter: _WalkPainter(t),
      ),
    ),
  );
}

class _WalkPainter extends CustomPainter {
  const _WalkPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    walk(
      canvas,
      Path()
        ..moveTo(0, h * 0.7)
        ..cubicTo(w * 0.3, -h * 0.2, w * 0.55, h * 1.3, w - 34, h * 0.45),
      t,
    );
    cross(
      canvas,
      Rect.fromCenter(center: Offset(w - 12, h * 0.42), width: 22, height: 22),
      ((t - 0.88) / 0.12).clamp(0, 1),
      nib(4.5, color: Hue.oxblood),
    );
  }

  @override
  bool shouldRepaint(_WalkPainter old) => old.t != t;
}
