import 'package:flutter/material.dart';

import 'native.dart';

class ProtectionCard extends StatefulWidget {
  final bool premium;
  final ValueChanged<bool> onRole;
  const ProtectionCard({
    super.key,
    required this.premium,
    required this.onRole,
  });
  @override
  State<ProtectionCard> createState() => _ProtectionCardState();
}

class _ProtectionCardState extends State<ProtectionCard>
    with WidgetsBindingObserver {
  bool roleOn = false;
  List<String> blocked = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final r = await Native.isRoleHeld();
    final l = await Native.log();
    if (!mounted) return;
    setState(() {
      roleOn = r;
      blocked = l;
    });
    widget.onRole(r);
  }

  Future<void> _activate() async {
    try {
      final ok = await Native.requestRole();
      if (!mounted) return;

      setState(() => roleOn = ok);
      widget.onRole(ok);

      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Call protection was not granted. Check your phone settings and try again.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Call protection error: $e'),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Widget _entry(String raw) {
    final f = raw.split('\t');
    if (f.length < 4) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(raw, style: const TextStyle(fontSize: 12)),
      );
    }
    final number = f[0], reason = f[1], detail = f[2], time = f[3];
    if (!widget.premium) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          '$number  -  $reason  -  $time',
          style: const TextStyle(fontSize: 12),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.block, size: 16, color: Colors.redAccent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  number,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                time,
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            reason,
            style: const TextStyle(
              color: Colors.orangeAccent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            detail,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              roleOn ? Icons.verified_user : Icons.warning_amber,
              color: roleOn ? Colors.greenAccent : Colors.orangeAccent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                roleOn
                    ? 'Call screening is ACTIVE'
                    : 'Call screening is NOT active',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        if (!roleOn) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _activate,
              child: const Text('Activate call protection'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Blocked calls',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
          ],
        ),
        if (blocked.isEmpty)
          const Text(
            'No calls blocked yet',
            style: TextStyle(color: Colors.white54),
          )
        else
          ...blocked.take(8).map(_entry),
        if (!widget.premium && blocked.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Premium shows detailed call information',
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ),
      ],
    ),
  );
}
