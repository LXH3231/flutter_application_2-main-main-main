// 路徑: lib/admin/admin_dashboard_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/api_service.dart';
import '../pages/auth/login_page.dart';
import '../services/local_storage.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with SingleTickerProviderStateMixin {
  List _users = [];
  bool _isLoading = true;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadUsers();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    final users = await ApiService.getAllUsersForAdmin();
    if (mounted) {
      setState(() {
        _users = users;
        _isLoading = false;
      });
    }
  }

  Future<void> _logout() async {
    await LocalStorage.logout();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginPage()),
            (route) => false,
      );
    }
  }

  void _showEditDialog(Map<String, dynamic> user) {
    final fNameCtrl = TextEditingController(text: user['fName']);
    final nNameCtrl = TextEditingController(text: user['nName']);
    final emailCtrl = TextEditingController(text: user['email']);
    final telCtrl = TextEditingController(text: user['tel'].toString());
    final addressCtrl = TextEditingController(text: user['address']);
    String mType = user['mType'] ?? 'STUDENT';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('編輯帳戶: ${user['mId']}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: fNameCtrl,
                  decoration: const InputDecoration(labelText: '全名 (fName)')),
              TextField(controller: nNameCtrl,
                  decoration: const InputDecoration(labelText: '暱稱 (nName)')),
              TextField(controller: emailCtrl,
                  decoration: const InputDecoration(labelText: '電郵 (Email)')),
              TextField(controller: telCtrl,
                  decoration: const InputDecoration(labelText: '電話 (Tel)'),
                  keyboardType: TextInputType.phone),
              TextField(controller: addressCtrl,
                  decoration: const InputDecoration(labelText: '地址 (Address)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: mType,
                decoration: const InputDecoration(labelText: '身份 (mType)'),
                items: const [
                  DropdownMenuItem(value: 'STUDENT', child: Text('學生 (STUDENT)')),
                  DropdownMenuItem(value: 'TEACHER', child: Text('老師 (TEACHER)')),
                  DropdownMenuItem(value: 'ADMIN', child: Text('管理員 (ADMIN)')),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => mType = val);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                setState(() => _isLoading = true);
                bool success = await ApiService.updateUserByAdmin({
                  'mId': user['mId'],
                  'fName': fNameCtrl.text,
                  'nName': nNameCtrl.text,
                  'email': emailCtrl.text,
                  'tel': telCtrl.text,
                  'address': addressCtrl.text,
                  'mType': mType,
                });
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(success ? "更新成功！" : "更新失敗！"),
                    backgroundColor: success ? Colors.green : Colors.red,
                  ));
                  _loadUsers();
                }
              },
              child: const Text('儲存修改'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FE),
      appBar: AppBar(
        title: const Text('管理員後台'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: '重新整理', onPressed: _loadUsers),
          IconButton(icon: const Icon(Icons.logout), tooltip: '登出', onPressed: _logout),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.people), text: '帳戶管理'),
            Tab(icon: Icon(Icons.flag), text: '檢舉管理'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUserManagement(),
          const ReportsManagementTab(),
        ],
      ),
    );
  }

  Widget _buildUserManagement() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _users.length,
      itemBuilder: (ctx, i) {
        final user = _users[i];
        return Card(
          elevation: 2,
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ExpansionTile(
            leading: CircleAvatar(
              backgroundColor: user['mType'] == 'ADMIN'
                  ? Colors.purple
                  : (user['mType'] == 'TEACHER' ? Colors.redAccent : Colors.blueAccent),
              child: Icon(
                user['mType'] == 'ADMIN' ? Icons.security
                    : (user['mType'] == 'TEACHER' ? Icons.school : Icons.person),
                color: Colors.white,
              ),
            ),
            title: Text("${user['fName']} (${user['mId']})",
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("${user['mType']} | 📞 ${user['tel']}"),
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("📧 電郵: ${user['email']}"),
                  Text("🏠 地址: ${user['address']}"),
                  const Divider(height: 24),
                  const Text("📚 已報名課程:",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: Colors.grey[100], borderRadius: BorderRadius.circular(8)),
                    child: Text(user['enrolled_courses'] ?? '無報名紀錄',
                        style: const TextStyle(color: Colors.black87, height: 1.5)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.edit),
                      label: const Text("編輯帳戶資料"),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber[700],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12)),
                      onPressed: () => _showEditDialog(user),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ══════════════════════════════════════════════════
//  檢舉管理 Tab
// ══════════════════════════════════════════════════
class ReportsManagementTab extends StatefulWidget {
  const ReportsManagementTab({super.key});

  @override
  State<ReportsManagementTab> createState() => _ReportsManagementTabState();
}

class _ReportsManagementTabState extends State<ReportsManagementTab> {
  String _filter = 'pending';

  static const List<Map<String, dynamic>> _banDurations = [
    {'label': '3 天',   'days': 3,    'icon': Icons.looks_3},
    {'label': '1 星期', 'days': 7,    'icon': Icons.view_week},
    {'label': '1 個月', 'days': 30,   'icon': Icons.calendar_month},
    {'label': '1 年',   'days': 365,  'icon': Icons.calendar_today},
    {'label': '永久',   'days': null, 'icon': Icons.block},
  ];

  // ─── 禁言時長選擇對話框 ───────────────────────────────
  Future<void> _showBanDialog(
      String reportId, String reportedUserId, String reportedDisplayName, String reportedText) async {
    int? selectedDays = 7;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Row(children: [
            Icon(Icons.gavel, color: Colors.red),
            SizedBox(width: 8),
            Text('選擇禁言時長'),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 被禁言帳號資訊
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.2)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.person, size: 14, color: Colors.red),
                    const SizedBox(width: 6),
                    Text(reportedDisplayName,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                  ]),
                  const SizedBox(height: 2),
                  Text('帳號 ID: $reportedUserId',
                      style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                ]),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: Colors.grey[100], borderRadius: BorderRadius.circular(8)),
                child: Text('"$reportedText"',
                    style: const TextStyle(
                        color: Colors.black54, fontSize: 13, fontStyle: FontStyle.italic)),
              ),
              const SizedBox(height: 16),
              const Text('禁言時長：', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _banDurations.map((d) {
                  final isSelected = selectedDays == d['days'];
                  final isPermanent = d['days'] == null;
                  return GestureDetector(
                    onTap: () => setDialogState(() => selectedDays = d['days']),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isPermanent ? Colors.red : Colors.deepPurple)
                            : Colors.grey[100],
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? (isPermanent ? Colors.red : Colors.deepPurple)
                              : Colors.grey[300]!,
                          width: 1.5,
                        ),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(d['icon'] as IconData,
                            size: 16,
                            color: isSelected
                                ? Colors.white
                                : (isPermanent ? Colors.red : Colors.grey[600])),
                        const SizedBox(width: 6),
                        Text(d['label'] as String,
                            style: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : (isPermanent ? Colors.red : Colors.black87),
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 13,
                            )),
                      ]),
                    ),
                  );
                }).toList(),
              ),
              if (selectedDays == null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8)),
                  child: const Row(children: [
                    Icon(Icons.warning_amber, color: Colors.red, size: 16),
                    SizedBox(width: 6),
                    Text('永久禁言無法撤回，請謹慎操作',
                        style: TextStyle(color: Colors.red, fontSize: 12)),
                  ]),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            ElevatedButton.icon(
              icon: const Icon(Icons.gavel, size: 16),
              label: Text(selectedDays == null ? '確認永久禁言' : '確認禁言'),
              style: ElevatedButton.styleFrom(
                backgroundColor: selectedDays == null ? Colors.red : Colors.deepPurple,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _executeBan(reportId, reportedUserId, reportedDisplayName, reportedText, selectedDays);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ─── 執行全域禁言（以 mId 為 key）────────────────────
  Future<void> _executeBan(
      String reportId, String userId, String displayName, String reason, int? days) async {
    DateTime? bannedUntil;
    if (days != null) {
      bannedUntil = DateTime.now().add(Duration(days: days));
    }

    final batch = FirebaseFirestore.instance.batch();

    // 1. 寫入 banned_users（以 mId 為 document ID）
    final banRef = FirebaseFirestore.instance.collection('banned_users').doc(userId);
    batch.set(banRef, {
      'userId': userId,
      'displayName': displayName,
      'bannedAt': FieldValue.serverTimestamp(),
      'bannedBy': 'admin',
      'reason': reason,
      'bannedUntil': bannedUntil != null ? Timestamp.fromDate(bannedUntil) : null,
      'durationDays': days,
    });

    // 2. 更新此 report
    final reportRef = FirebaseFirestore.instance.collection('reports').doc(reportId);
    batch.update(reportRef, {
      'status': 'banned',
      'processedAt': FieldValue.serverTimestamp(),
      'processedBy': 'admin',
      'banDurationDays': days,
    });

    await batch.commit();

    // 3. 把同一 userId 的其他 pending reports 也標為 banned
    final pendingReports = await FirebaseFirestore.instance
        .collection('reports')
        .where('reportedUserId', isEqualTo: userId)
        .get();
    for (final doc in pendingReports.docs) {
      if ((doc.data()['status'] ?? '') == 'pending') {
        await doc.reference.update({
          'status': 'banned',
          'processedAt': FieldValue.serverTimestamp(),
          'processedBy': 'admin',
        });
      }
    }

    if (mounted) {
      final durationText = days == null ? '永久' : '$days 天';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('⛔ $displayName ($userId) 已被全域禁言 $durationText'),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ));
    }
  }

  Future<void> _dismissReport(String reportId) async {
    // 先讀取 report 取得 reportedUserId 和 chatCollection
    final reportDoc = await FirebaseFirestore.instance
        .collection('reports')
        .doc(reportId)
        .get();
    final data = reportDoc.data() as Map<String, dynamic>? ?? {};
    final reportedUserId = data['reportedUserId'] ?? data['reportedUser'] ?? '';
    final chatCollection = data['chatCollection'] ?? '';

    final batch = FirebaseFirestore.instance.batch();

    // 1. 更新 report 狀態
    batch.update(
      FirebaseFirestore.instance.collection('reports').doc(reportId),
      {
        'status': 'dismissed',
        'processedAt': FieldValue.serverTimestamp(),
        'processedBy': 'admin',
      },
    );

    // 2. 刪除對應的 chat_bans 記錄（駁回 = 解除禁言）
    if (reportedUserId.isNotEmpty && chatCollection.isNotEmpty) {
      final banDocId = '${chatCollection}_$reportedUserId';
      batch.delete(
        FirebaseFirestore.instance.collection('chat_bans').doc(banDocId),
      );
    }

    await batch.commit();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('✅ 已駁回此檢舉，禁言已解除'),
        backgroundColor: Colors.grey,
        duration: Duration(seconds: 2),
      ));
    }
  }

  Future<void> _unbanUser(String reportId, String userId, String displayName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('解除禁言'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('確定要解除以下帳號的全域禁言嗎？'),
          const SizedBox(height: 8),
          Text(displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Text('帳號 ID: $userId', style: TextStyle(color: Colors.grey[600], fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('確認解除')),
        ],
      ),
    );
    if (confirm != true) return;

    final batch = FirebaseFirestore.instance.batch();

    // 1. 刪除全域禁言
    batch.delete(FirebaseFirestore.instance.collection('banned_users').doc(userId));

    // 2. 更新 report 狀態
    batch.update(FirebaseFirestore.instance.collection('reports').doc(reportId), {
      'status': 'dismissed',
      'processedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    // 3. 刪除所有相關的 chat_bans 記錄（跨所有聊天室）
    final chatBansSnapshot = await FirebaseFirestore.instance
        .collection('chat_bans')
        .get();
    for (final doc in chatBansSnapshot.docs) {
      if ((doc.data()['userId'] ?? '') == userId) {
        await doc.reference.delete();
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('✅ 已解除 $displayName 的禁言'),
        backgroundColor: Colors.green,
      ));
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending': return Colors.orange;
      case 'banned': return Colors.red;
      case 'dismissed': return Colors.grey;
      default: return Colors.blue;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pending': return '待審核';
      case 'banned': return '已禁言';
      case 'dismissed': return '已駁回';
      default: return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // 過濾器
      Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          const Text('篩選：',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in [
                  ('all', '全部', Colors.deepPurple),
                  ('pending', '待審核', Colors.orange),
                  ('banned', '已禁言', Colors.red),
                  ('dismissed', '已駁回', Colors.grey),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(f.$2),
                      selected: _filter == f.$1,
                      selectedColor: f.$3.withOpacity(0.2),
                      checkmarkColor: f.$3,
                      labelStyle: TextStyle(
                        color: _filter == f.$1 ? f.$3 : Colors.black54,
                        fontWeight: _filter == f.$1 ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) => setState(() => _filter = f.$1),
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      ),

      // 檢舉列表（client-side 過濾，不需要 Composite Index）
      Expanded(
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('reports')
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('錯誤：${snapshot.error}'));
            }

            final allDocs = snapshot.data?.docs ?? [];
            final docs = _filter == 'all'
                ? allDocs
                : allDocs.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return (data['status'] ?? 'pending') == _filter;
            }).toList();

            if (docs.isEmpty) {
              return Center(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.check_circle_outline, color: Colors.green[300], size: 56),
                  const SizedBox(height: 16),
                  Text(
                    _filter == 'pending' ? '目前沒有待審核的檢舉 🎉' : '沒有符合的紀錄',
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                ]),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: docs.length,
              itemBuilder: (ctx, i) {
                final doc = docs[i];
                final data = doc.data() as Map<String, dynamic>;
                final status = data['status'] ?? 'pending';

                // 支援新舊兩種格式
                final reportedUserId = data['reportedUserId'] ?? data['reportedUser'] ?? '';
                final reportedDisplayName = data['reportedDisplayName'] ?? data['reportedUser'] ?? 'Unknown';
                final reportedText = data['reportedText'] ?? '';
                final reportedByDisplayName = data['reportedByDisplayName'] ?? data['reportedBy'] ?? '';
                final channelName = data['channelName'] ?? '';
                final teacherName = data['teacherName'] ?? '';
                final timestamp = data['timestamp'] as Timestamp?;
                final banDays = data['banDurationDays'];

                return Card(
                  elevation: 2,
                  margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                        color: _statusColor(status).withOpacity(0.4), width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // 標題行
                      Row(children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: _statusColor(status).withOpacity(0.15),
                          child: Icon(Icons.flag, color: _statusColor(status), size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(reportedDisplayName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15)),
                            // 顯示帳號 ID（mId）
                            Text('ID: $reportedUserId',
                                style: TextStyle(color: Colors.grey[500], fontSize: 11)),
                            if (timestamp != null)
                              Text(_formatTimestamp(timestamp),
                                  style: TextStyle(color: Colors.grey[400], fontSize: 10)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _statusColor(status).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: _statusColor(status).withOpacity(0.5)),
                            ),
                            child: Text(_statusLabel(status),
                                style: TextStyle(
                                    color: _statusColor(status),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                          ),
                          if (status == 'banned' && banDays != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              banDays == null ? '永久' : '$banDays 天',
                              style: TextStyle(color: Colors.grey[500], fontSize: 11),
                            ),
                          ],
                        ]),
                      ]),

                      const SizedBox(height: 10),

                      // 被檢舉內容
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey[200]!),
                        ),
                        child: Text('"$reportedText"',
                            style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black87,
                                fontStyle: FontStyle.italic)),
                      ),

                      const SizedBox(height: 8),

                      Wrap(spacing: 8, runSpacing: 4, children: [
                        _infoChip(Icons.person_outline,
                            '檢舉人: $reportedByDisplayName', Colors.blue),
                        _infoChip(Icons.live_tv, '頻道: $channelName', Colors.purple),
                        if (teacherName.isNotEmpty)
                          _infoChip(Icons.school, '教師: $teacherName', Colors.teal),
                      ]),

                      // 操作（pending）
                      if (status == 'pending') ...[
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.close, size: 16),
                              label: const Text('駁回'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey[600],
                                side: BorderSide(color: Colors.grey[400]!),
                              ),
                              onPressed: () => _dismissReport(doc.id),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.gavel, size: 16),
                              label: const Text('禁言'),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white),
                              onPressed: () => _showBanDialog(
                                  doc.id, reportedUserId, reportedDisplayName, reportedText),
                            ),
                          ),
                        ]),
                      ],

                      // 解除（banned）
                      if (status == 'banned') ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.lock_open, size: 16),
                            label: const Text('解除全域禁言'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.orange,
                              side: const BorderSide(color: Colors.orange),
                            ),
                            onPressed: () => _unbanUser(
                                doc.id, reportedUserId, reportedDisplayName),
                          ),
                        ),
                      ],
                    ]),
                  ),
                );
              },
            );
          },
        ),
      ),
    ]);
  }

  Widget _infoChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w500)),
      ]),
    );
  }

  String _formatTimestamp(Timestamp ts) {
    final dt = ts.toDate().toLocal();
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}