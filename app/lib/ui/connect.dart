import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/source.dart';
import 'app.dart';
import 'widgets.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _server = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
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
    return Scaffold(
      body: MapBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Text(
                        'Marawder',
                        style: text.displaySmall?.copyWith(fontSize: 52),
                      ),
                      Text(
                        tr(
                          'Sort your photos while they travel to your server.',
                        ),
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (Platform.isAndroid) ...[
                        FilledButton.icon(
                          onPressed: _busy ? null : _scan,
                          icon: const Icon(Icons.qr_code_scanner),
                          label: Text(tr('Scan the QR code')),
                        ),
                        Text(
                          tr(
                            'It is on your server, on the "My account" page. Or connect with your password:',
                          ),
                        ),
                      ],
                      TextField(
                        controller: _server,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: tr('Server address'),
                          hintText: 'photos.example.com',
                        ),
                      ),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.username],
                        decoration: InputDecoration(labelText: tr('Email')),
                      ),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _login(),
                        decoration: InputDecoration(labelText: tr('Password')),
                      ),
                      if (_error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      FilledButton(
                        onPressed: _busy ? null : _login,
                        child: Text(_busy ? tr('Connecting…') : tr('Connect')),
                      ),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(App.read(context).startDemo),
                        child: Text(tr('Try without a server')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
