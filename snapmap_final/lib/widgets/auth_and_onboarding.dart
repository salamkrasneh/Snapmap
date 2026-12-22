import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/snapmap_service.dart';

class AuthDialog extends StatefulWidget {
  final VoidCallback onSuccess;
  const AuthDialog({super.key, required this.onSuccess});

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  bool _isSignUp = false;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = SnapmapService.client;
      final email = _emailCtrl.text.trim();
      final pass = _passCtrl.text;
      if (_isSignUp) {
        final uname = _userCtrl.text
            .trim()
            .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
        if (email.isEmpty || pass.length < 6 || uname.isEmpty) {
          throw Exception('Enter valid email, username, and 6+ char password.');
        }
        final res = await client.auth.signUp(email: email, password: pass);
        if (res.user != null) {
          if (res.session == null) {
            throw Exception(
              'Account created. Please confirm your email or disable Confirm Email in Supabase.',
            );
          }
          await client.from('profiles').upsert({
            'id': res.user!.id,
            'username': uname,
            'full_name': '',
            'bio': '',
            'avatar_url': '',
            'onboarded': false,
          });
        }
      } else {
        await client.auth.signInWithPassword(email: email, password: pass);
      }
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSuccess();
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(_isSignUp ? 'Create Account' : 'Sign in to Snapmap'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isSignUp)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: _userCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email *',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password *',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            _isSignUp = !_isSignUp;
            _error = null;
          }),
          child: Text(_isSignUp ? 'Sign In instead' : 'New? Sign Up'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0284C7),
            foregroundColor: Colors.white,
          ),
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_isSignUp ? 'Sign Up' : 'Sign In'),
        ),
      ],
    );
  }
}

class OnboardingDialog extends StatefulWidget {
  final String userId;
  final String username;
  final VoidCallback onDone;

  const OnboardingDialog({
    super.key,
    required this.userId,
    required this.username,
    required this.onDone,
  });

  @override
  State<OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends State<OnboardingDialog> {
  final _nameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text('Welcome to Snapmap, @${widget.username}!'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Complete your photographer profile so the community can recognize your work.',
            style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Display Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bioCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Photography Bio',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0284C7),
            foregroundColor: Colors.white,
          ),
          onPressed: _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  await SnapmapService.client.from('profiles').update({
                    'full_name': _nameCtrl.text.trim().isEmpty
                        ? widget.username
                        : _nameCtrl.text.trim(),
                    'bio': _bioCtrl.text.trim(),
                    'onboarded': true,
                  }).eq('id', widget.userId);
                  if (mounted) {
                    Navigator.of(context).pop();
                    widget.onDone();
                  }
                },
          child: const Text('Start Exploring'),
        ),
      ],
    );
  }
}

class ReportDialog extends StatefulWidget {
  final String targetType;
  final String targetId;
  final String label;
  final String? userId;

  const ReportDialog({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.label,
    this.userId,
  });

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  static const _reasons = [
    'Inappropriate or explicit content',
    'Copyright infringement',
    'Spam or misleading location',
    'Unsafe or restricted private property',
    'Other',
  ];

  String _reason = _reasons.first;
  final _detailsCtrl = TextEditingController();
  bool _submitting = false;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text('Report ${widget.targetType == 'poi' ? 'Location' : 'Photo'}'),
      content: _done
          ? Text('Thank you. Your report for "${widget.label}" has been logged for review.')
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: _reason,
                    isExpanded: true,
                    items: _reasons
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _reason = v);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Reason',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _detailsCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Details (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_done ? 'Done' : 'Cancel'),
        ),
        if (!_done)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
            ),
            onPressed: _submitting
                ? null
                : () async {
                    setState(() => _submitting = true);
                    await SnapmapService.submitReport(
                      targetType: widget.targetType,
                      targetId: widget.targetId,
                      reason: _reason,
                      details: _detailsCtrl.text,
                      reportedBy: widget.userId,
                    );
                    if (mounted) setState(() {
                      _submitting = false;
                      _done = true;
                    });
                  },
            child: const Text('Submit Report'),
          ),
      ],
    );
  }
}
