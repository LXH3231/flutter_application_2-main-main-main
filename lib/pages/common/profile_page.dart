// Path: lib/pages/common/profile_page.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/user_provider.dart';
import '../../services/api_service.dart';
import '../../services/local_storage.dart';
import '../auth/login_page.dart'; // Ensure this path is correct for logout redirection

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _isEditing = false;
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _fNameCtrl;
  late TextEditingController _nNameCtrl;
  late TextEditingController _telCtrl;
  late TextEditingController _addressCtrl;

  @override
  void initState() {
    super.initState();
    final user = Provider.of<UserProvider>(context, listen: false);
    _fNameCtrl = TextEditingController(text: user.fName);
    _nNameCtrl = TextEditingController(text: user.nName);
    _telCtrl = TextEditingController(text: user.tel.toString());
    _addressCtrl = TextEditingController(text: user.address);
  }

  @override
  void dispose() {
    _fNameCtrl.dispose();
    _nNameCtrl.dispose();
    _telCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    
    bool success = await ApiService.updateProfile(
      mId: userProvider.mId,
      fName: _fNameCtrl.text,
      nName: _nNameCtrl.text,
      tel: _telCtrl.text,
      address: _addressCtrl.text,
    );

    if (success) {
      await LocalStorage.saveUserInfo({
        'mId': userProvider.mId,
        'fName': _fNameCtrl.text,
        'nName': _nNameCtrl.text,
        'mType': userProvider.mType,
        'email': userProvider.email,
        'tel': _telCtrl.text,
        'address': _addressCtrl.text,
      });
      await userProvider.loadUser(); 
      setState(() => _isEditing = false);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Profile updated successfully!"), backgroundColor: Colors.green));
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Update failed. Please try again."), backgroundColor: Colors.red));
    }
  }

  // ===== Logout Function =====
  Future<void> _handleLogout() async {
    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to log out?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Logout", style: TextStyle(color: Colors.red))),
        ],
      ),
    ) ?? false;

    if (confirm && mounted) {
      await Provider.of<UserProvider>(context, listen: false).logout();
      
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<UserProvider>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FE),
      appBar: AppBar(
        title: const Text("My Profile"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(_isEditing ? Icons.save : Icons.edit, color: const Color(0xFF6366F1)),
            onPressed: () {
              if (_isEditing) {
                _saveProfile();
              } else {
                setState(() => _isEditing = true);
              }
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF6366F1), width: 3)),
                child: const CircleAvatar(radius: 50, backgroundColor: Colors.white, child: Icon(Icons.person, size: 50, color: Colors.grey)),
              ),
              const SizedBox(height: 16),
              Text(user.email, style: const TextStyle(color: Colors.grey, fontSize: 16)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFF6366F1).withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                child: Text(user.mType, style: const TextStyle(color: Color(0xFF6366F1), fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 30),
              
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5))]),
                child: Column(
                  children: [
                    _buildField("Full Name", _fNameCtrl, Icons.badge),
                    const Divider(height: 30),
                    _buildField("Nickname", _nNameCtrl, Icons.face),
                    const Divider(height: 30),
                    _buildField("Phone", _telCtrl, Icons.phone, isNumber: true),
                    const Divider(height: 30),
                    _buildField("Address", _addressCtrl, Icons.location_on),
                  ],
                ),
              ),
              
              const SizedBox(height: 30),
              
              if (_isEditing)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 55),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  onPressed: _saveProfile,
                  child: const Text("Save Changes", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                
              if (_isEditing) const SizedBox(height: 16),

              // ===== Logout Button =====
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: const Icon(Icons.logout),
                label: const Text("Log Out", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                onPressed: _handleLogout,
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController ctrl, IconData icon, {bool isNumber = false}) {
    return TextFormField(
      controller: ctrl,
      enabled: _isEditing,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: _isEditing ? Colors.black : Colors.grey[700]),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.grey),
        prefixIcon: Icon(icon, color: _isEditing ? const Color(0xFF6366F1) : Colors.grey),
        border: _isEditing ? OutlineInputBorder(borderRadius: BorderRadius.circular(10)) : InputBorder.none,
        contentPadding: _isEditing ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12) : EdgeInsets.zero,
      ),
      validator: (v) => v!.isEmpty ? "Required" : null,
    );
  }
}
