// Path: lib/pages/student/viewer_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/ivs_service.dart';

class ViewerPage extends StatefulWidget {
  final Channel channel;
  final String? userId;
  final String? displayName;

  const ViewerPage({
    super.key,
    required this.channel,
    this.userId,
    this.displayName,
  });

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  VideoPlayerController? _videoController;
  bool _isLoading = true;
  bool _isLive = false;
  String? _errorMessage;
  bool _isMuted = false;
  bool _isInFullScreen = false; // ✅ 追蹤是否正在全螢幕

  final TextEditingController _messageController = TextEditingController();
  bool _showChat = true;
  late final String _chatCollectionName;

  final Set<String> _localBannedUserIds = {};

  String get _userId =>
      widget.userId ?? 'guest_${DateTime.now().millisecondsSinceEpoch % 10000}';
  String get _displayName => widget.displayName ?? 'Guest';

  @override
  void initState() {
    super.initState();
    _chatCollectionName = widget.channel.chatCollectionName;
    _initPlayer();
    _listenToBans();
  }

  void _listenToBans() {
    FirebaseFirestore.instance
        .collection('chat_bans')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      final now = DateTime.now();
      final bannedIds = <String>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['chatCollection'] != _chatCollectionName) continue;
        final bannedUntil = (data['bannedUntil'] as Timestamp?)?.toDate();
        final userId = data['userId'] ?? '';
        if (bannedUntil != null &&
            now.isBefore(bannedUntil) &&
            userId.isNotEmpty) {
          bannedIds.add(userId);
        }
      }
      setState(() {
        _localBannedUserIds.clear();
        _localBannedUserIds.addAll(bannedIds);
      });
    });
  }

  Future<void> _initPlayer() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      _videoController?.dispose();
      _videoController = null;
      if (widget.channel.playbackUrl.isEmpty) {
        throw Exception('No playback URL');
      }
      final controller = VideoPlayerController.networkUrl(
          Uri.parse(widget.channel.playbackUrl));
      await controller.initialize();
      controller.play();
      controller.setVolume(_isMuted ? 0 : 1);
      _videoController = controller;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLive = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLive = false;
          _errorMessage = '主播未開播';
        });
      }
    }
  }

  /// ✅ 安全刷新：先退出全螢幕，再重建播放器
  Future<void> _safeRefresh() async {
    if (_isInFullScreen) {
      // 先退出全螢幕，等頁面 pop 完成後再刷新
      _isInFullScreen = false;
      Navigator.of(context).pop(); // pop 全螢幕頁面
      // 等一幀讓全螢幕頁面完全銷毀
      await Future.delayed(const Duration(milliseconds: 300));
    }
    await _initPlayer();
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _videoController?.setVolume(_isMuted ? 0 : 1);
    });
  }

  /// ✅ 全螢幕：強制橫屏 + 隱藏系統 UI
  void _enterFullScreen() {
    if (_videoController == null || !_isLive) return;

    _isInFullScreen = true;

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenPlayer(
          videoController: _videoController!,
          isMuted: _isMuted,
          onToggleMute: _toggleMute,
          onRefresh: _safeRefresh, // ✅ 用安全刷新
          channelName: widget.channel.teacherName ?? widget.channel.name,
        ),
      ),
    ).then((_) {
      _isInFullScreen = false;
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      // 刷新 setState 確保小窗播放器也更新
      if (mounted) setState(() {});
    });
  }

  // ─── 發送訊息前檢查禁言 ─────────────
  void _sendMessage() async {
    if (_messageController.text.trim().isEmpty) return;

    final now = DateTime.now();
    final myId = _userId;

    try {
      final chatBanDoc = await FirebaseFirestore.instance
          .collection('chat_bans')
          .doc('${_chatCollectionName}_$myId')
          .get();
      if (chatBanDoc.exists) {
        final bannedUntil = (chatBanDoc['bannedUntil'] as Timestamp).toDate();
        if (now.isBefore(bannedUntil)) {
          final remaining = bannedUntil.difference(now);
          final mins = remaining.inMinutes;
          final secs = remaining.inSeconds % 60;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('⛔ 你在此聊天室被禁言，還剩 ${mins}分${secs}秒'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ));
          }
          return;
        }
      }
    } catch (_) {}

    try {
      final banDoc = await FirebaseFirestore.instance
          .collection('banned_users')
          .doc(myId)
          .get();
      if (banDoc.exists) {
        final data = banDoc.data() as Map<String, dynamic>;
        final bannedUntilRaw = data['bannedUntil'];
        if (bannedUntilRaw == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('⛔ 你已被管理員永久禁言'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 3),
            ));
          }
          return;
        }
        final bannedUntil = (bannedUntilRaw as Timestamp).toDate();
        if (now.isBefore(bannedUntil)) {
          final remaining = bannedUntil.difference(now);
          final days = remaining.inDays;
          final hours = remaining.inHours % 24;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('⛔ 你已被管理員禁言，還剩 ${days}天${hours}小時'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ));
          }
          return;
        }
      }
    } catch (_) {}

    FirebaseFirestore.instance.collection(_chatCollectionName).add({
      'userId': _userId,
      'displayName': _displayName,
      'text': _messageController.text.trim(),
      'timestamp': FieldValue.serverTimestamp(),
    });
    _messageController.clear();
  }

  // ─── 檢舉留言 ──
  void _reportMessage(Map<String, dynamic> messageData, String messageDocId) {
    final reportedUserId = messageData['userId'] ?? '';
    final reportedDisplayName = messageData['displayName'] ?? 'Unknown';
    final reportedText = messageData['text'] ?? '';

    if (reportedUserId.isEmpty) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1a1a2e),
        title: const Row(children: [
          Icon(Icons.flag, color: Colors.orange),
          SizedBox(width: 8),
          Text('檢舉留言', style: TextStyle(color: Colors.white)),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('被檢舉用戶：$reportedDisplayName',
                style: const TextStyle(
                    color: Colors.orange, fontWeight: FontWeight.bold)),
            Text('帳號 ID：$reportedUserId',
                style: TextStyle(color: Colors.grey[500], fontSize: 11)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8)),
              child: Text('"$reportedText"',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: const Row(children: [
                Icon(Icons.timer, color: Colors.orange, size: 16),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '確認後：此帳號在本聊天室禁言 30 分鐘，並通知管理員審核。',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ),
              ]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.flag, size: 16),
            label: const Text('確認檢舉'),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              final bannedUntil =
                  DateTime.now().add(const Duration(minutes: 30));

              await FirebaseFirestore.instance
                  .collection('chat_bans')
                  .doc('${_chatCollectionName}_$reportedUserId')
                  .set({
                'userId': reportedUserId,
                'displayName': reportedDisplayName,
                'chatCollection': _chatCollectionName,
                'channelName': widget.channel.name,
                'bannedUntil': Timestamp.fromDate(bannedUntil),
                'bannedAt': FieldValue.serverTimestamp(),
                'bannedByUserId': _userId,
                'bannedByDisplayName': _displayName,
                'type': 'user_report',
              });

              setState(() => _localBannedUserIds.add(reportedUserId));

              await FirebaseFirestore.instance.collection('reports').add({
                'reportedUserId': reportedUserId,
                'reportedDisplayName': reportedDisplayName,
                'reportedText': reportedText,
                'reportedByUserId': _userId,
                'reportedByDisplayName': _displayName,
                'chatCollection': _chatCollectionName,
                'channelName': widget.channel.name,
                'teacherName': widget.channel.teacherName ?? '',
                'messageId': messageDocId,
                'timestamp': FieldValue.serverTimestamp(),
                'status': 'pending',
              });

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(
                      '✅ 已檢舉 $reportedDisplayName，此聊天室禁言 30 分鐘'),
                  backgroundColor: Colors.orange,
                  duration: const Duration(seconds: 3),
                ));
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _messageController.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Row(children: [
          if (_isLive) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: Colors.red, borderRadius: BorderRadius.circular(4)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 8, color: Colors.white),
                SizedBox(width: 4),
                Text('LIVE',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
              ]),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.channel.name,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 16)),
                  if (widget.channel.teacherName != null)
                    Text(widget.channel.teacherName!,
                        style:
                            TextStyle(color: Colors.grey[400], fontSize: 12)),
                ]),
          ),
        ]),
        actions: [
          IconButton(
            icon: Icon(
                _showChat ? Icons.chat : Icons.chat_bubble_outline,
                color: Colors.white),
            onPressed: () => setState(() => _showChat = !_showChat),
            tooltip: _showChat ? '隱藏聊天室' : '顯示聊天室',
          ),
        ],
      ),
      body: Column(children: [
        AspectRatio(aspectRatio: 16 / 9, child: _buildPlayer()),
        Expanded(child: _showChat ? _buildChatRoom() : _buildStreamerInfo()),
      ]),
    );
  }

  Widget _buildPlayer() {
    if (_isLoading) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 12),
            Text('載入中...', style: TextStyle(color: Colors.white70)),
          ]),
        ),
      );
    }
    if (_errorMessage != null || !_isLive || _videoController == null) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.tv_off, size: 48, color: Colors.grey[600]),
            const SizedBox(height: 12),
            Text(_errorMessage ?? '主播未開播',
                style: TextStyle(color: Colors.grey[400], fontSize: 16)),
            const SizedBox(height: 8),
            Text(
                '等待 ${widget.channel.teacherName ?? widget.channel.name} 開始直播',
                style: TextStyle(color: Colors.grey[600], fontSize: 13)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _initPlayer,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重試'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white),
            ),
          ]),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(child: VideoPlayer(_videoController!)),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.6),
                  Colors.transparent,
                ],
              ),
            ),
            child: Row(
              children: [
                _playerIconButton(Icons.refresh, _initPlayer),
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text('LIVE',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white)),
                ),
                const Spacer(),
                _playerIconButton(
                  _isMuted ? Icons.volume_off : Icons.volume_up,
                  _toggleMute,
                ),
                _playerIconButton(Icons.fullscreen, _enterFullScreen),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _playerIconButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.35),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  // ✅ 判斷是否為主播訊息
  bool _isTeacherMessage(String userId, String displayName) {
    // 方法1: userId 就是此頻道的 teacherId
    if (widget.channel.teacherId != null &&
        widget.channel.teacherId!.isNotEmpty &&
        userId == widget.channel.teacherId) {
      return true;
    }
    // 方法2: 前綴判斷（相容舊訊息）
    if (userId.startsWith('TEACHER_') ||
        displayName.startsWith('主播_') ||
        displayName.startsWith('Streamer_')) {
      return true;
    }
    return false;
  }

// ✅ 取得聊天室顯示名稱（主播若沒名字就用頻道的 teacherName）
String _getChatDisplayName(String userId, String displayName) {
  if (_isTeacherMessage(userId, displayName)) {
    // 優先使用頻道的 teacherName，再用 displayName，最後用 "Live Streamer"
    final name = widget.channel.teacherName?.isNotEmpty == true
        ? widget.channel.teacherName!
        : (displayName.isNotEmpty &&
               displayName != userId &&
               !displayName.startsWith('TEACHER_') &&
               !displayName.startsWith('主播_') &&
               !displayName.startsWith('Streamer_'))
            ? displayName
            : 'Live Streamer';
    return name;
  }
  return displayName;
}

  Widget _buildChatRoom() {
    return Container(
      color: const Color(0xFF1a1a2e),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.3),
            border: const Border(
                bottom: BorderSide(color: Colors.white12, width: 0.5)),
          ),
          child: Row(children: [
            const Icon(Icons.chat_bubble, size: 16, color: Colors.white54),
            const SizedBox(width: 8),
            const Text('聊天室',
                style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.bold,
                    fontSize: 14)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.deepPurple.withOpacity(0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('👤 $_displayName',
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ),
          ]),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection(_chatCollectionName)
                .orderBy('timestamp', descending: false)
                .limitToLast(50)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline,
                            color: Colors.red[300], size: 32),
                        const SizedBox(height: 8),
                        Text('聊天室載入失敗',
                            style: TextStyle(color: Colors.grey[500])),
                      ]),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: Colors.white54));
              }
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline,
                            color: Colors.grey[700], size: 40),
                        const SizedBox(height: 12),
                        Text('還沒有消息',
                            style: TextStyle(color: Colors.grey[500])),
                        const SizedBox(height: 4),
                        Text('說點什麼吧！',
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 13)),
                      ]),
                );
              }

              final messages = snapshot.data!.docs;
              return ListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final doc = messages[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final text = data['text'] ?? '';
                  final userId = data['userId'] ?? data['username'] ?? '';
                  final rawDisplayName = data['displayName'] ?? data['username'] ?? userId;

                  final isMe = userId == _userId;
                  final isStreamer = _isTeacherMessage(userId, rawDisplayName);
                  final isLocalBanned = _localBannedUserIds.contains(userId);

                  if (isLocalBanned) return const SizedBox.shrink();

                  // ✅ 取得正確的顯示名稱
                  final chatName = _getChatDisplayName(userId, rawDisplayName);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 檢舉按鈕（非自己、非主播）
                          if (!isMe && !isStreamer)
                            GestureDetector(
                              onTap: () => _reportMessage(data, doc.id),
                              child: Padding(
                                padding:
                                    const EdgeInsets.only(right: 6, top: 2),
                                child: Icon(Icons.flag,
                                    size: 14, color: Colors.orange[300]),
                              ),
                            ),
                          // 身份標籤
                          if (isStreamer)
                            _badge('主播', Colors.red)
                          else if (isMe)
                            _badge('我', Colors.amber),
                          // ✅ 暱稱（主播會顯示 teacherName）
                          Text('$chatName: ',
                              style: TextStyle(
                                color: isStreamer
                                    ? Colors.red[300]
                                    : isMe
                                        ? Colors.amber
                                        : Colors.deepPurple[200],
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              )),
                          // 訊息
                          Expanded(
                            child: Text(text,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 13)),
                          ),
                        ]),
                  );
                },
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.5),
            border: const Border(
                top: BorderSide(color: Colors.white12, width: 0.5)),
          ),
          child: SafeArea(
            top: false,
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: '說點什麼...',
                    hintStyle: TextStyle(color: Colors.grey[600]),
                    filled: true,
                    fillColor: Colors.grey[900],
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _sendMessage(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _sendMessage,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                      color: Colors.deepPurple, shape: BoxShape.circle),
                  child:
                      const Icon(Icons.send, color: Colors.white, size: 20),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
          color: color.withOpacity(0.3),
          borderRadius: BorderRadius.circular(3)),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildStreamerInfo() {
    return Container(
      color: const Color(0xFF1a1a2e),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: Colors.deepPurple,
            child: Text(
              (widget.channel.teacherName ?? widget.channel.name).isNotEmpty
                  ? (widget.channel.teacherName ?? widget.channel.name)[0]
                      .toUpperCase()
                  : '?',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.channel.teacherName ?? widget.channel.name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  Text(_isLive ? '🔴 直播中' : '⚪ 未開播',
                      style: TextStyle(
                          color: _isLive ? Colors.green : Colors.grey[500],
                          fontSize: 14)),
                ]),
          ),
        ]),
        const SizedBox(height: 24),
        _buildInfoRow('頻道名稱', widget.channel.name),
        if (widget.channel.teacherId != null)
          _buildInfoRow('教師 ID', widget.channel.teacherId!),
        _buildInfoRow('聊天室', _chatCollectionName),
        if (widget.channel.latencyMode != null)
          _buildInfoRow('延遲模式',
              widget.channel.latencyMode == 'LOW' ? '低延遲' : '標準'),
      ]),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Text('$label: ',
            style: TextStyle(color: Colors.grey[500], fontSize: 13)),
        Expanded(
          child: Text(value,
              style: TextStyle(color: Colors.grey[300], fontSize: 13),
              overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// ✅ 全螢幕橫屏播放器（獨立頁面，不 dispose controller）
// ═══════════════════════════════════════════════════════════════
class _FullScreenPlayer extends StatefulWidget {
  final VideoPlayerController videoController;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final Future<void> Function() onRefresh;
  final String channelName;

  const _FullScreenPlayer({
    required this.videoController,
    required this.isMuted,
    required this.onToggleMute,
    required this.onRefresh,
    required this.channelName,
  });

  @override
  State<_FullScreenPlayer> createState() => _FullScreenPlayerState();
}

class _FullScreenPlayerState extends State<_FullScreenPlayer> {
  bool _showControls = true;
  late bool _muted;

  @override
  void initState() {
    super.initState();
    _muted = widget.isMuted;
    _scheduleHideControls();
  }

  void _scheduleHideControls() {
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _onTapVideo() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    widget.onToggleMute();
  }

  void _exitFullScreen() {
    Navigator.of(context).pop();
  }

  /// ✅ 全螢幕內刷新：先退出全螢幕，再由父頁面重建播放器
  void _refreshStream() {
    widget.onRefresh(); // 這會先 pop 全螢幕，再重建 controller
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _onTapVideo,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ✅ 視頻撐滿螢幕
            Center(
              child: AspectRatio(
                aspectRatio: widget.videoController.value.aspectRatio,
                child: VideoPlayer(widget.videoController),
              ),
            ),

            // 頂部控制列
            if (_showControls)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withOpacity(0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: _exitFullScreen,
                          child: const Icon(Icons.arrow_back,
                              color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.circle,
                                  size: 6, color: Colors.white),
                              SizedBox(width: 4),
                              Text('LIVE',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(widget.channelName,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15),
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // 底部控制列
            if (_showControls)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withOpacity(0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        _controlButton(Icons.refresh, _refreshStream),
                        const Spacer(),
                        _controlButton(
                          _muted ? Icons.volume_off : Icons.volume_up,
                          _toggleMute,
                        ),
                        const SizedBox(width: 12),
                        _controlButton(
                            Icons.fullscreen_exit, _exitFullScreen),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _controlButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.4),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}