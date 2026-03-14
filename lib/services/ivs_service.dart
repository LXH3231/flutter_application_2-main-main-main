// Path: lib/services/ivs_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

/// 頻道模型 - 增加 teacherId 用於聊天室綁定
class Channel {
  final String id;
  final String name;
  final String playbackUrl;
  final bool isLive;
  final String? latencyMode;
  final String? teacherId;
  final String? teacherName;
  final String? ingestEndpoint;

  Channel({
    required this.id,
    required this.name,
    required this.playbackUrl,
    required this.isLive,
    this.latencyMode,
    this.teacherId,
    this.teacherName,
    this.ingestEndpoint,
  });

  /// 獲取聊天室 Collection 名稱
  String get chatCollectionName {
    final chatId = teacherId ?? id;
    return 'messages_$chatId';
  }

  factory Channel.fromJson(Map<String, dynamic> json) {
    final tags = json['tags'] as Map<String, dynamic>? ?? {};

    return Channel(
      id: json['id'] ?? json['arn']?.split('/')?.last ?? '',
      name: json['name'] ?? '未命名頻道',
      playbackUrl: json['playbackUrl'] ?? '',
      isLive: json['isLive'] ?? false,
      latencyMode: json['latencyMode'],
      teacherId: tags['teacherId'] ?? json['teacherId'],
      teacherName: tags['teacherName'] ?? json['teacherName'],
      ingestEndpoint: json['ingestEndpoint'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'playbackUrl': playbackUrl,
      'isLive': isLive,
      'latencyMode': latencyMode,
      'teacherId': teacherId,
      'teacherName': teacherName,
      'ingestEndpoint': ingestEndpoint,
    };
  }
}

/// IVS API 服務
class IVSApiService {
  // ✅ 使用 getIVSChannels Lambda Function URL
  static const String _apiUrl =
      'https://4vuvkyig4nhnrsxkjdpemxs5by0lujul.lambda-url.ap-northeast-1.on.aws/';

  // 備用：ivs-channel-manager
  static const String _fallbackApiUrl =
      'https://22ye7xklsuy2agzcjmgy5p36lm0spvkw.lambda-url.ap-northeast-1.on.aws/';

  /// ✅ 獲取所有頻道列表（包含 isLive 狀態）
  static Future<List<Channel>> fetchChannels() async {
    try {
      print('📡 Fetching channels from getIVSChannels Lambda...');

      final response = await http
          .get(Uri.parse(_apiUrl))
          .timeout(const Duration(seconds: 15));

      print('📡 Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true && data['channels'] != null) {
          final List<dynamic> channelsJson = data['channels'];
          final channels =
              channelsJson.map((ch) => Channel.fromJson(ch)).toList();
          print('✅ Loaded ${channels.length} channels from API');
          return channels;
        }
      }

      // 主 API 失敗，嘗試備用
      return await _fetchFromFallbackApi();
    } catch (e) {
      print('❌ Primary API failed: $e');
      return await _fetchFromFallbackApi();
    }
  }

  /// ✅ 只獲取正在直播的頻道
  static Future<List<Channel>> fetchLiveChannels() async {
    final allChannels = await fetchChannels();
    final liveChannels = allChannels.where((ch) => ch.isLive).toList();
    print('🔴 Live channels: ${liveChannels.length} / ${allChannels.length}');
    return liveChannels;
  }

  /// 備用 API
  static Future<List<Channel>> _fetchFromFallbackApi() async {
    try {
      print('📡 Trying fallback API...');

      final response = await http
          .post(
            Uri.parse(_fallbackApiUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'action': 'list'}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true && data['channels'] != null) {
          final List<dynamic> channelsJson = data['channels'];
          final channels =
              channelsJson.map((ch) => Channel.fromJson(ch)).toList();
          print('✅ Loaded ${channels.length} channels from fallback');
          return channels;
        }
      }

      throw Exception('Failed to load channels');
    } catch (e) {
      print('❌ Fallback API also failed: $e');
      rethrow;
    }
  }

  /// 獲取單個頻道詳情
  static Future<Channel?> getChannelDetails(String channelArn) async {
    try {
      final response = await http
          .post(
            Uri.parse(_fallbackApiUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'action': 'verify',
              'channelArn': channelArn,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['success'] == true && data['exists'] == true) {
          final ch = data['channel'];
          return Channel(
            id: ch['arn']?.split('/')?.last ?? '',
            name: ch['name'] ?? '',
            playbackUrl: ch['playbackUrl'] ?? '',
            isLive: ch['state'] == 'LIVE',
            ingestEndpoint: ch['ingestEndpoint'],
          );
        }
      }

      return null;
    } catch (e) {
      print('❌ Get channel details failed: $e');
      return null;
    }
  }
}