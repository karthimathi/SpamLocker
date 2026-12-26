import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ad_service.dart';
import 'auth_screen.dart';
import 'info_screens.dart';
import 'native.dart';
import 'repeat_alerts_screen.dart';
import 'protection_card.dart';
import 'spam_screen.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  AdService.init();
  runApp(const BMindApp());
}

class BMindApp extends StatelessWidget {
  const BMindApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'BMind',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF6C5CE7),
        ),
        home: const Gate(),
      );
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (c, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return s.data == null ? const AuthScreen() : const HomeScreen();
        },
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late SharedPreferences p;
  bool ready = false, roleOn = false;
  bool? _commPremium;
  StreamSubscription? _planSub, _spamSub, _commSub;
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat(reverse: true);

  bool get contacts => p.getBool('contacts') ?? false;
  bool get blockUnknown => p.getBool('blockUnknown') ?? false;
  bool get blockSpam => p.getBool('blockSpam') ?? false;
  bool get premium {
    if (!(p.getBool('premium') ?? false)) return false;
    final until = p.getInt('premiumUntil') ?? 0;
    return until == 0 || DateTime.now().millisecondsSinceEpoch < until;
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((v) {
      p = v;
      _listen();
      Native.syncFrom(p);
      if (mounted) setState(() => ready = true);
    });
  }

  void _listen() {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = FirebaseFirestore.instance.collection('users').doc(uid);
    _planSub = doc.snapshots().listen((d) async {
      final data = d.data();
      final manual = data?['premium'] == true;
      final until =
          (data?['premiumUntil'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      final active = manual || until > DateTime.now().millisecondsSinceEpoch;
      p.setBool('premium', active);
      p.setInt('premiumUntil', manual ? 0 : until);
      Native.syncFrom(p);
      if (_commSub == null || _commPremium != active) {
        _commPremium = active;
        _startCommunity(active);
      }
      if (mounted) setState(() {});
    }, onError: (_) {});
    _spamSub = doc.collection('spam').snapshots().listen((q) {
      Native.setSpam(q.docs.map((e) => e.id).toList());
    }, onError: (_) {});
  }

  // Standard: top 10 community numbers. Premium: the full list.
  void _startCommunity(bool prem) {
  _commSub?.cancel();
  _commSub = null;

  // Standard: no automatic community spam detection
  if (!prem) {
    Native.setCommunity([]);
    return;
  }

  // Premium: synchronize the full available community list
  final q = FirebaseFirestore.instance
      .collection('spamDB')
      .where('count', isGreaterThanOrEqualTo: kCommunityThreshold)
      .orderBy('count', descending: true)
      .limit(kPremiumSyncLimit);

  _commSub = q.snapshots().listen((s) {
    Native.setCommunity(
      s.docs.map((d) => '${d.id}:${d.data()['count'] ?? 0}').toList(),
    );
  }, onError: (_) {});
}

  @override
  void dispose() {
    _planSub?.cancel();
    _spamSub?.cancel();
    _commSub?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _snack(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  Future<void> _set(String key, bool v) async {
    await p.setBool(key, v);
    await Native.syncFrom(p);
    if (mounted) setState(() {});
  }

  Future<void> _contacts(bool v) async {
    if (v) {
      final s = await Permission.contacts.request();
      if (!s.isGranted) {
        if (!mounted) return;
        _snack('Contacts permission was not allowed');
        return;
      }
    }
    await _set('contacts', v);
  }

  void _unknownChanged(bool v) {
    if (premium) {
      _set('blockUnknown', v);
    } else {
      _upsell();
    }
  }

  void _upsell() => showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Premium - coming soon'),
          content: const Text(
              'Premium will give unlimited reports, automatic spam detection from the full community list, unknown and private number blocking, repeated caller blocking, detailed call information and no ads.\n\nPaid Premium is not available yet. Thank you for your interest!'),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
          ],
        ),
      );

  // ---------- Account ----------
  Future<void> _clearLocal() async {
    for (final k in ['contacts', 'blockUnknown', 'blockSpam', 'premium']) {
      await p.setBool(k, false);
    }
    await p.setInt('premiumUntil', 0);
    await Native.syncFrom(p);
    await Native.setSpam([]);
    await Native.setCommunity([]);
  }

  Future<void> _logout() async {
    await _clearLocal();
    await FirebaseAuth.instance.signOut();
  }

  Future<void> _deleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete account'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(
              'This permanently deletes your account and your reported numbers list. It cannot be undone. Enter your password to confirm.'),
          const SizedBox(height: 12),
          TextField(
            controller: pass,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(
          email: user.email!, password: pass.text));
      final spam = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('spam')
          .get();
      for (final d in spam.docs) {
        await d.reference.delete();
      }
      await _clearLocal();
      await user.delete();
    } on FirebaseAuthException catch (_) {
      if (mounted) _snack('Could not delete. Check your password and try again');
    } catch (_) {
      if (mounted) _snack('Something went wrong. Please try again');
    }
  }

  // ---------- Widgets ----------
  Widget _tile(IconData icon, String title, String sub, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        secondary: Icon(icon),
        title: Text(title),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );

  Widget _feature(String text, bool on) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(on ? Icons.check_circle : Icons.cancel,
              size: 18, color: on ? Colors.greenAccent : Colors.white38),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final active = roleOn && (blockSpam || (premium && blockUnknown));
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    return Scaffold(
      body: AnimatedBg(
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              Expanded(
                child: Text('Hello,\n${email.split('@').first}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: premium ? const Color(0xFFFFB300) : Colors.white24,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(premium ? 'PREMIUM' : 'STANDARD',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: premium ? Colors.black : Colors.white)),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'help') Navigator.push(context, fade(const HelpScreen()));
                  if (v == 'terms') Navigator.push(context, fade(const TermsScreen()));
                  if (v == 'out') _logout();
                  if (v == 'delete') _deleteAccount();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'help', child: Text('Help')),
                  PopupMenuItem(value: 'terms', child: Text('Terms and Conditions')),
                  PopupMenuItem(value: 'out', child: Text('Log out')),
                  PopupMenuItem(value: 'delete', child: Text('Delete account')),
                ],
              ),
            ]),
            const SizedBox(height: 20),
            Center(
              child: ScaleTransition(
                scale: Tween(begin: 0.92, end: 1.08).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: active
                          ? [const Color(0xFF00E676), const Color(0xFF00B0FF)]
                          : [Colors.grey.shade700, Colors.grey.shade600],
                    ),
                    boxShadow: [
                      BoxShadow(
                          color: (active ? Colors.greenAccent : Colors.black)
                              .withValues(alpha: 0.5),
                          blurRadius: 30,
                          spreadRadius: 4),
                    ],
                  ),
                  child: Icon(active ? Icons.shield : Icons.shield_outlined,
                      size: 64, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: Text(active ? 'Protection ON' : 'Protection OFF',
                    key: ValueKey(active),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 20),
            ProtectionCard(
              premium: premium,
              onRole: (r) {
                if (mounted && r != roleOn) setState(() => roleOn = r);
              },
            ),
            const SizedBox(height: 16),
            Glass(
              child: Column(children: [
                _tile(Icons.contacts, 'Allow contacts',
                    'Your saved contacts are never blocked', contacts, _contacts),
                _tile(
                    Icons.help_outline,
                    'Block unknown numbers',
                    premium ? 'Blocks private and unsaved numbers' : 'Premium feature',
                    premium && blockUnknown,
                    _unknownChanged),
                _tile(
                    Icons.report_gmailerrorred,
                    'Block spam calls',
                    premium
                        ? 'Premium: automatic spam detection'
                        : 'Standard: blocks numbers you report',
                    blockSpam, (v) async {
                  await _set('blockSpam', v);
                  if (v) AdService.showForStandard(premium: premium);
                }),
                ListTile(
                  leading: const Icon(Icons.list_alt),
                  title: const Text('My spam numbers'),
                  subtitle: Text(
                      premium
                          ? 'Add or delete numbers you reported'
                          : 'Report up to $kMaxReports numbers',
                      style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, fade(SpamScreen(premium: premium))),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Repeated Call Protection'),
                  subtitle: const Text(
                    'Configure repeat-call alerts and view alert history',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    fade(const RepeatAlertsScreen()),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Glass(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(premium ? 'Premium plan' : 'Standard plan',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                _feature('Report up to $kMaxReports spam numbers', true),
                _feature('Automatic community spam detection', premium),
                _feature('Unlimited reports', premium),
                _feature('Automatic detection from the full community list', premium),
                _feature('Block unknown and private numbers', premium),
                _feature('Block repeated callers', premium),
                _feature('Detailed call information', premium),
                _feature('No advertisements', premium),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: premium ? null : _upsell,
                    child: Text(premium
                        ? 'You are on Premium'
                        : 'Premium - coming soon'),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}