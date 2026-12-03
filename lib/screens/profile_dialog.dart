import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../services/auth_service.dart';
import '../widgets/password_field.dart';
import '../widgets/user_avatar.dart';

/// Prompts the user to pick a profile photo from gallery and uploads it.
/// Returns `null` on success, `'cancelled'` if dismissed, or an error string.
Future<String?> pickAndUploadProfilePhoto(AuthService auth) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 90,
    );
    if (picked == null) return 'cancelled';
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return 'Selected image file was empty.';
    return await auth.uploadAvatar(bytes, filename: picked.name);
  } catch (_) {
    return 'Could not pick an image from your device.';
  }
}

Future<void> showProfileDialog(BuildContext context, AuthService auth) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ProfileDialog(auth: auth),
  );
}

class _ProfileDialog extends StatefulWidget {
  final AuthService auth;
  const _ProfileDialog({required this.auth});

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  final _profileKey = GlobalKey<FormState>();
  final _passwordKey = GlobalKey<FormState>();

  final _first = TextEditingController();
  final _last = TextEditingController();
  final _middle = TextEditingController();
  final _contact = TextEditingController();
  final _age = TextEditingController();
  final _bio = TextEditingController();

  final _currentPw = TextEditingController();
  final _newPw = TextEditingController();
  final _confirmPw = TextEditingController();

  UserProfile? _profile;
  bool _loading = true;
  bool _savingProfile = false;
  bool _savingPw = false;
  bool _uploadingAvatar = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _middle.dispose();
    _contact.dispose();
    _age.dispose();
    _bio.dispose();
    _currentPw.dispose();
    _newPw.dispose();
    _confirmPw.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await widget.auth.fetchProfile() ?? AuthService.currentProfile;
    if (p?.hasAvatar == true && AuthService.avatarBytes == null) {
      await widget.auth.fetchAvatar();
    }
    if (!mounted) return;
    setState(() {
      _profile = p;
      if (p != null) {
        _first.text = p.firstName;
        _last.text = p.lastName;
        _middle.text = p.middleName ?? '';
        _contact.text = p.contactNumber ?? '';
        _age.text = p.age != null ? '${p.age}' : '';
        _bio.text = p.bio ?? '';
      }
      _loading = false;
    });
  }

  Future<void> _uploadPhoto() async {
    setState(() {
      _uploadingAvatar = true;
      _statusMsg = null;
    });
    final res = await pickAndUploadProfilePhoto(widget.auth);
    if (!mounted) return;
    setState(() {
      _uploadingAvatar = false;
      if (res == 'cancelled') return;
      _profile = AuthService.currentProfile ?? _profile;
      _statusIsError = res != null;
      _statusMsg = res ?? 'Profile picture updated!';
    });
  }

  Future<void> _saveProfile() async {
    if (!(_profileKey.currentState?.validate() ?? false)) return;
    setState(() {
      _savingProfile = true;
      _statusMsg = null;
    });
    final err = await widget.auth.updateProfile(
      firstName: _first.text.trim(),
      lastName: _last.text.trim(),
      middleName: _middle.text.trim(),
      contactNumber: _contact.text.trim().replaceAll(RegExp(r'[\s-]'), ''),
      age: int.parse(_age.text.trim()),
      bio: _bio.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _savingProfile = false;
      _profile = AuthService.currentProfile ?? _profile;
      _statusIsError = err != null;
      _statusMsg = err ?? 'Profile updated successfully.';
    });
  }

  Future<void> _changePassword() async {
    if (!(_passwordKey.currentState?.validate() ?? false)) return;
    setState(() {
      _savingPw = true;
      _statusMsg = null;
    });
    final err = await widget.auth.changePassword(
      currentPassword: _currentPw.text,
      newPassword: _newPw.text,
    );
    if (!mounted) return;
    setState(() {
      _savingPw = false;
      _statusIsError = err != null;
      _statusMsg = err ?? 'Password updated successfully.';
      if (err == null) {
        _currentPw.clear();
        _newPw.clear();
        _confirmPw.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final prof = _profile;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentPadding: EdgeInsets.zero,
      content: SizedBox(
        width: 490,
        child: _loading
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Facebook-style cover + overlapping circular avatar header
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.bottomLeft,
                      children: [
                        Container(
                          height: 108,
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF0B3B68),
                                Color(0xFF1877F2),
                                Color(0xFF38BDF8),
                              ],
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.topRight,
                            child: IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close_rounded, color: Colors.white),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          bottom: -36,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: p.surface,
                              shape: BoxShape.circle,
                            ),
                            child: UserAvatar(
                              username: prof?.username,
                              radius: 40,
                              showCameraBadge: true,
                              onTap: _uploadingAvatar ? null : _uploadPhoto,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 44),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      prof != null && prof.fullName.isNotEmpty
                                          ? prof.fullName
                                          : '@${prof?.username ?? 'user'}',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '@${prof?.username ?? ''} · ${prof?.role ?? 'patient'}'
                                      '${(prof?.email ?? '').isNotEmpty ? ' · ${prof!.email}' : ''}',
                                      style: TextStyle(fontSize: 12.5, color: p.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: _uploadingAvatar ? null : _uploadPhoto,
                                icon: _uploadingAvatar
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.add_a_photo_rounded, size: 16),
                                label: Text(_uploadingAvatar ? 'Uploading...' : 'Upload Photo'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                ),
                              ),
                            ],
                          ),
                          if (_statusMsg != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _statusIsError
                                    ? fade(p.danger, 0.14)
                                    : fade(p.success, 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _statusMsg!,
                                style: TextStyle(
                                  color: _statusIsError ? p.danger : p.success,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                          const Divider(height: 24),
                          Form(
                            key: _profileKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Profile Details',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _bio,
                                  maxLength: 240,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    labelText: 'Bio / Status (optional)',
                                    hintText: 'Add a short note shown on your dashboard profile',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _first,
                                  decoration: const InputDecoration(labelText: 'First name'),
                                  validator: (v) => Validators.name(v, label: 'First name'),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _last,
                                  decoration: const InputDecoration(labelText: 'Last name'),
                                  validator: (v) => Validators.name(v, label: 'Last name'),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _middle,
                                  decoration: const InputDecoration(
                                    labelText: 'Middle name (optional)',
                                  ),
                                  validator: (v) => Validators.name(
                                    v,
                                    label: 'Middle name',
                                    required: false,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextFormField(
                                        controller: _contact,
                                        decoration: const InputDecoration(
                                          labelText: 'Contact number',
                                        ),
                                        validator: Validators.contact,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _age,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(labelText: 'Age'),
                                        validator: Validators.age,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                FilledButton(
                                  onPressed: _savingProfile ? null : _saveProfile,
                                  child: Text(_savingProfile ? 'Saving...' : 'Save profile'),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 26),
                          Form(
                            key: _passwordKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Change Password',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _currentPw,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Current password',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                PasswordField(
                                  controller: _newPw,
                                  label: 'New password',
                                  onChanged: (_) => setState(() {}),
                                  validator: Validators.password,
                                ),
                                PasswordStrengthMeter(password: _newPw.text),
                                const SizedBox(height: 8),
                                PasswordField(
                                  controller: _confirmPw,
                                  label: 'Confirm new password',
                                  validator: (v) => Validators.confirm(v, _newPw.text),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: _savingPw ? null : _changePassword,
                                  child: Text(
                                    _savingPw ? 'Updating...' : 'Update password',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
