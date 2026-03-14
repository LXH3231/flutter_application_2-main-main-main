// Path: lib/pages/teacher/teacher_home.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/language_provider.dart';
import '../../models/member_model.dart';
import '../../services/local_storage.dart';
import '../../services/channel_service.dart';

import '../common/profile_page.dart';
import 'create_course_page.dart';
import 'course_management.dart';
import 'assignment_management.dart';
import 'live_history.dart';

class TeacherHomePage extends StatefulWidget {
  const TeacherHomePage({super.key});

  @override
  State<TeacherHomePage> createState() => _TeacherHomePageState();
}

class _TeacherHomePageState extends State<TeacherHomePage> {
  int _currentIndex = 0;
  TeacherProfile? _profile;

  // ✅ 頻道狀態
  TeacherChannel? _channel;
  bool _isLoadingChannel = true;
  bool _isCreatingChannel = false;
  bool _isVerifying = false; // ✅ 新增：驗證中狀態
  String? _channelError;

  // MediaPipe HTML 基礎 URL
  static const String _mediaPipeBaseUrl =
      'https://d2kry3pmi7k9be.cloudfront.net/MediaPipe.html';

  final List<Widget> _pages = [
    const SizedBox(), // Dashboard (index 0)
    const CourseManagementPage(),
    const AssignmentManagementPage(),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() async {
    final info = await LocalStorage.getUserInfo();
    if (mounted) {
      setState(() {
        _profile = TeacherProfile(
          mId: info['mId'] ?? '',
          fName: info['fName'] ?? 'Teacher',
          nName: info['nName'] ?? '',
          email: info['email'] ?? '',
          mType: 'TEACHER',
          address: info['address'] ?? 'N/A',
          tel: int.tryParse(info['tel']?.toString() ?? '0') ?? 0,
        );
      });

      // ✅ 載入頻道資訊（僅從 Firestore，不驗證 AWS）
      _loadChannelFromFirestore(info['mId'] ?? '');
    }
  }

  // ✅ 僅從 Firestore 載入頻道資訊（快速顯示）
  Future<void> _loadChannelFromFirestore(String mId) async {
    if (mId.isEmpty) {
      setState(() {
        _isLoadingChannel = false;
        _channelError = 'Missing teacher ID';
      });
      return;
    }

    setState(() {
      _isLoadingChannel = true;
      _channelError = null;
    });

    try {
      final channel = await ChannelService.getTeacherChannel(mId);
      if (mounted) {
        setState(() {
          _channel = channel;
          _isLoadingChannel = false;
        });
        
        if (channel != null) {
          print('📺 已載入頻道: ${channel.channelArn}');
        } else {
          print('📺 尚未設定頻道');
        }
      }
    } catch (e) {
      print('載入頻道失敗: $e');
      if (mounted) {
        setState(() {
          _isLoadingChannel = false;
          _channelError = e.toString();
        });
      }
    }
  }

  // ✅ 驗證並獲取頻道（啟動直播前調用）
  Future<TeacherChannel?> _verifyAndGetChannel() async {
    if (_profile == null) return null;

    setState(() {
      _isVerifying = true;
      _channelError = null;
    });

    try {
      // ✅ 使用 getVerifiedChannel，會驗證 AWS 並在需要時重新創建
      final channel = await ChannelService.getVerifiedChannel(
        _profile!.mId,
        _profile!.fName,
      );

      if (mounted) {
        setState(() {
          _channel = channel;
          _isVerifying = false;
        });
      }
      
      return channel;
    } catch (e) {
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _channelError = e.toString();
        });
      }
      return null;
    }
  }

  // ✅ 創建或獲取頻道
  Future<void> _createOrGetChannel() async {
    if (_profile == null) return;

    setState(() {
      _isCreatingChannel = true;
      _channelError = null;
    });

    try {
      final channel = await ChannelService.getOrCreateChannel(
        _profile!.mId,
        _profile!.fName,
      );

      if (mounted) {
        setState(() {
          _channel = channel;
          _isCreatingChannel = false;
        });

        if (channel != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ 頻道已準備就緒！',
                  style: TextStyle(color: Colors.white)),
              backgroundColor: Color(0xFF4CAF50),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCreatingChannel = false;
          _channelError = e.toString();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ 錯誤: $e',
                style: const TextStyle(color: Colors.white)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ✅ 啟動直播 - 每次都驗證頻道
  Future<void> _launchLive() async {
    if (_profile == null) return;

    // ✅ 每次啟動前都驗證頻道
    setState(() {
      _isVerifying = true;
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            ),
            SizedBox(width: 12),
            Text('正在驗證頻道...', style: TextStyle(color: Colors.white)),
          ],
        ),
        backgroundColor: Color(0xFF6366F1),
        duration: Duration(seconds: 10),
      ),
    );

    try {
      // ✅ 驗證並獲取頻道（會自動處理過期頻道）
      final channel = await _verifyAndGetChannel();
      
      // 關閉驗證中的 SnackBar
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      
      if (channel == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ 無法獲取頻道: ${_channelError ?? "未知錯誤"}',
                style: const TextStyle(color: Colors.white)),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // ✅ 更新最後直播時間
      await ChannelService.updateLastLiveTime(_profile!.mId);

      // 構建帶參數的 URL
      final uri = Uri.parse(_mediaPipeBaseUrl).replace(queryParameters: {
        'channelId': _profile!.mId,
        'ingestServer': channel.ingestServer,
        'streamKey': channel.streamKey,
        'playbackUrl': channel.playbackUrl,
        'teacherName': _profile!.fName,
      });

      print('🚀 啟動直播: $uri');

      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('無法開啟直播頁面', style: TextStyle(color: Colors.white)),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ 啟動失敗: $e',
                style: const TextStyle(color: Colors.white)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ✅ 強制重新創建頻道
  Future<void> _forceRecreateChannel() async {
    if (_profile == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重新創建頻道？'),
        content: const Text('這將刪除現有頻道並創建新的頻道。\n\n⚠️ 舊的播放網址將失效！\n\n確定要繼續嗎？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('確定重建'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isCreatingChannel = true;
      _channelError = null;
    });

    try {
      final channel = await ChannelService.forceRecreateChannel(
        _profile!.mId,
        _profile!.fName,
      );

      if (mounted) {
        setState(() {
          _channel = channel;
          _isCreatingChannel = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ 新頻道已創建！',
                style: TextStyle(color: Colors.white)),
            backgroundColor: Color(0xFF4CAF50),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCreatingChannel = false;
          _channelError = e.toString();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ 創建失敗: $e',
                style: const TextStyle(color: Colors.white)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // ✅ 刷新頻道狀態
  Future<void> _refreshChannel() async {
    if (_profile == null) return;
    
    setState(() {
      _isLoadingChannel = true;
      _channelError = null;
    });
    
    await _loadChannelFromFirestore(_profile!.mId);
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);

    Widget content = _profile == null
        ? const Center(
            child: CircularProgressIndicator(color: Color(0xFF6366F1)))
        : (_currentIndex == 0 ? _buildDashboard(lang) : _pages[_currentIndex]);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FE),
      body: content,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        backgroundColor: Colors.white,
        elevation: 10,
        indicatorColor: const Color(0xFF6366F1).withOpacity(0.2),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard, color: Color(0xFF6366F1)),
              label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.video_library_outlined),
              selectedIcon: Icon(Icons.video_library, color: Color(0xFF6366F1)),
              label: 'Courses'),
          NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment, color: Color(0xFF6366F1)),
              label: 'Tasks'),
        ],
      ),
      floatingActionButton: _currentIndex == 1
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CreateCoursePage())),
              icon: const Icon(Icons.add),
              label: Text(lang.t('create_course'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildDashboard(LanguageProvider lang) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _refreshChannel,
        color: const Color(0xFF6366F1),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Welcome Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lang.t('welcome'),
                          style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(_profile?.fName ?? 'Teacher',
                          style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E293B))),
                      // ✅ 顯示教師 ID
                      Text('ID: ${_profile?.mId ?? 'N/A'}',
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[500])),
                    ],
                  ),
                  InkWell(
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const ProfilePage())),
                    borderRadius: BorderRadius.circular(50),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: const Color(0xFF6366F1), width: 2)),
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: Colors.white,
                        child: Text(_profile?.fName[0] ?? 'T',
                            style: const TextStyle(
                                color: Color(0xFF6366F1),
                                fontSize: 22,
                                fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 40),

              // ✅ 2. Hero Action: Start Live（顯示頻道狀態）
              _buildLiveCard(),

              const SizedBox(height: 40),
              const Text("Workspace",
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B))),
              const SizedBox(height: 16),

              // 3. 實用工作區捷徑
              Row(
                children: [
                  _buildShortcutCard(
                    title: "My Courses",
                    subtitle: "Manage content",
                    icon: Icons.video_library_rounded,
                    color: Colors.indigo,
                    onTap: () => setState(() => _currentIndex = 1),
                  ),
                  const SizedBox(width: 16),
                  _buildShortcutCard(
                    title: "Tasks",
                    subtitle: "Review works",
                    icon: Icons.assignment_rounded,
                    color: Colors.teal,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _buildShortcutCard(
                    title: "Live History",
                    subtitle: "Past sessions",
                    icon: Icons.history_rounded,
                    color: Colors.orange,
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const LiveHistoryPage())),
                  ),
                  const SizedBox(width: 16),
                  _buildShortcutCard(
                    title: "Profile",
                    subtitle: "Edit account",
                    icon: Icons.person_rounded,
                    color: Colors.blueGrey,
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const ProfilePage())),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ✅ 直播卡片 - 顯示頻道狀態
  Widget _buildLiveCard() {
    final bool isLoading = _isLoadingChannel || _isCreatingChannel || _isVerifying;
    
    return GestureDetector(
      onTap: isLoading ? null : _launchLive,
      onLongPress: _channel != null ? _forceRecreateChannel : null,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _channel != null
                ? [const Color(0xFF4CAF50), const Color(0xFF66BB6A)] // 綠色：已設定
                : [const Color(0xFFFF416C), const Color(0xFFFF4B2B)], // 紅色：未設定
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: (_channel != null
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFFFF416C))
                  .withOpacity(0.4),
              blurRadius: 20,
              offset: const Offset(0, 10),
            )
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle),
                  child: isLoading
                      ? const SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : const Icon(Icons.podcasts, color: Colors.white, size: 36),
                ),
                // ✅ 頻道狀態標籤
                _buildStatusBadge(),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              _getCardTitle(),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _getCardSubtitle(),
              style: TextStyle(
                  color: Colors.white.withOpacity(0.9),
                  fontSize: 15,
                  height: 1.4),
            ),
            

            
            // ✅ 顯示錯誤訊息
            if (_channelError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.white, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _channelError!,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                    // ✅ 重試按鈕
                    TextButton(
                      onPressed: _createOrGetChannel,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        '重試',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ✅ 狀態標籤
  Widget _buildStatusBadge() {
    if (_isLoadingChannel) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.3),
            borderRadius: BorderRadius.circular(20)),
        child: const Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            ),
            SizedBox(width: 6),
            Text("Loading...",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }

    if (_isCreatingChannel) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.orange, borderRadius: BorderRadius.circular(20)),
        child: const Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            ),
            SizedBox(width: 6),
            Text("Creating...",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }
    
    if (_isVerifying) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.blue, borderRadius: BorderRadius.circular(20)),
        child: const Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            ),
            SizedBox(width: 6),
            Text("Verifying...",
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }

    if (_channel != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: const Row(
          children: [
            Icon(Icons.check_circle, color: Color(0xFF4CAF50), size: 16),
            SizedBox(width: 6),
            Text("READY",
                style: TextStyle(
                    color: Color(0xFF4CAF50), fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: const Row(
        children: [
          Icon(Icons.add_circle_outline, color: Color(0xFFFF416C), size: 16),
          SizedBox(width: 6),
          Text("NEW",
              style: TextStyle(
                  color: Color(0xFFFF416C), fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  String _getCardTitle() {
    if (_isLoadingChannel) return "Loading...";
    if (_isCreatingChannel) return "Creating Channel...";
    if (_isVerifying) return "Verifying Channel...";
    if (_channel != null) return "Start Broadcasting";
    return "Create Live Channel";
  }

  String _getCardSubtitle() {
    if (_isLoadingChannel) return "Checking your channel status...";
    if (_isCreatingChannel) return "Setting up your personal live channel...";
    if (_isVerifying) return "Verifying channel with AWS...";
    if (_channel != null) {
      return "Your channel is ready! Tap to start streaming.";
    }
    return "First time? Tap to create your personal live channel.";
  }

  Widget _buildShortcutCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: color.withOpacity(0.08),
                  blurRadius: 15,
                  offset: const Offset(0, 8))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 16),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF1E293B)))),
              const SizedBox(height: 4),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(subtitle,
                      style:
                          TextStyle(color: Colors.grey[500], fontSize: 12))),
            ],
          ),
        ),
      ),
    );
  }
}