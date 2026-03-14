// Path: lib/pages/teacher/teacher_course_content_page.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path; 
import 'package:url_launcher/url_launcher.dart'; 
import 'package:open_filex/open_filex.dart'; 

import '../../models/course_model.dart';
import '../../services/api_service.dart'; 
import '../../services/file_service.dart';
import '../../services/local_storage.dart';
import '../common/video_player_page.dart'; 

class TeacherCourseContentPage extends StatefulWidget {
  final Course course;
  const TeacherCourseContentPage({super.key, required this.course});

  @override
  State<TeacherCourseContentPage> createState() => _TeacherCourseContentPageState();
}

class _TeacherCourseContentPageState extends State<TeacherCourseContentPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FileService _fileService = FileService();
  List _lessons = [];
  List<Map<String, dynamic>> _materials = [];
  bool _isLoading = true;

  void _showLoading() {
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
  }

  void _hideLoading() {
    if (Navigator.of(context).canPop()) { Navigator.of(context).pop(); }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future _loadData() async {
    if (!mounted) return; 
    setState(() => _isLoading = true);
    final user = await LocalStorage.getUserInfo();
    try {
      final lData = await ApiService.getCourseContent(widget.course.id, user['mId'] ?? '');
      final fData = await _fileService.getFiles(courseId: widget.course.id);
      if (mounted) {
        setState(() {
          _lessons = lData['lessons'] ?? [];
          if (fData['success'] == true) {
            _materials = List<Map<String, dynamic>>.from(fData['files'] ?? []);
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addLessonDialog() {
    final nameCtrl = TextEditingController();
    final durCtrl = TextEditingController();
    File? selectedVideo;
    bool isDialogUploading = false; 

    showDialog(
      context: context,
      barrierDismissible: false, 
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Add New Lesson"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: "Lesson Name")),
              TextField(controller: durCtrl, decoration: const InputDecoration(labelText: "Duration (min)"), keyboardType: TextInputType.number),
              const SizedBox(height: 15),
              ElevatedButton.icon(
                icon: Icon(selectedVideo == null ? Icons.video_library : Icons.check_circle, color: selectedVideo == null ? Colors.blue : Colors.green),
                label: Text(selectedVideo == null ? "Select Video" : "Selected (${path.basename(selectedVideo!.path)})"),
                onPressed: isDialogUploading ? null : () async { 
                  final result = await FilePicker.platform.pickFiles(type: FileType.video);
                  if (result != null && result.files.single.path != null) {
                    setDialogState(() => selectedVideo = File(result.files.single.path!));
                  }
                },
              ),
              if (isDialogUploading) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
            ],
          ),
          actions: [
            TextButton(onPressed: isDialogUploading ? null : () => Navigator.pop(context), child: const Text("Cancel")),
            ElevatedButton(
              onPressed: (isDialogUploading || selectedVideo == null || nameCtrl.text.isEmpty) ? null : () async {
                setDialogState(() => isDialogUploading = true); 
                final user = await LocalStorage.getUserInfo();
                
                final res = await _fileService.uploadFile(
                  selectedVideo!, path.basename(selectedVideo!.path), userId: user['mId'] ?? 'unknown', courseIds: [widget.course.id]
                );

                if (mounted) {
                  if (res['success'] == true) {
                    final addLessonResult = await ApiService.addLesson(
                      cId: widget.course.id, lName: nameCtrl.text, videoUrl: res['file_url'], duration: durCtrl.text.isEmpty ? '0' : durCtrl.text,
                    );
                    if (addLessonResult['success'] == true) {
                      Navigator.pop(context); 
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Uploaded Successfully!"), backgroundColor: Colors.green));
                      _loadData(); 
                    } else {
                      setDialogState(() => isDialogUploading = false); 
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("DB Error: ${addLessonResult['message']}"), backgroundColor: Colors.red));
                    }
                  } else {
                    setDialogState(() => isDialogUploading = false); 
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Upload Failed: ${res['error']}"), backgroundColor: Colors.red));
                  }
                }
              },
              child: isDialogUploading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text("Upload"),
            )
          ],
        ),
      ),
    );
  }

  Future _uploadMaterial() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;
    
    _showLoading(); 
    final user = await LocalStorage.getUserInfo();
    File file = File(result.files.single.path!);
    final res = await _fileService.uploadFile(
      file, result.files.single.name, userId: user['mId'] ?? 'unknown', courseIds: [widget.course.id]
    );
    _hideLoading(); 

    if (mounted) {
      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Material Uploaded!"), backgroundColor: Colors.green));
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed: ${res['error']}"), backgroundColor: Colors.red));
      }
    }
  }

  // ✅ 下載檔案並呼叫系統「選擇開啟方式」的邏輯 (這段同時給教材與影片使用)
  Future<void> _downloadAndOpenFile(String fileUrl, String fileName) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      messenger.showSnackBar(SnackBar(content: Text('Downloading $fileName...'), duration: const Duration(seconds: 2)));
      
      final safeUrl = fileUrl.trim().replaceAll(' ', '%20');
      final result = await _fileService.downloadToPrivateDirectory(safeUrl, fileName);
      
      messenger.hideCurrentSnackBar();
      
      if (result['success'] == true) {
        final openResult = await OpenFilex.open(result['path']);
        if (openResult.type != ResultType.done && mounted) {
          messenger.showSnackBar(SnackBar(content: Text("No app found to open this file: ${openResult.message}")));
        }
      } else {
        if (mounted) messenger.showSnackBar(SnackBar(content: Text("Download failed: ${result['error']}")));
      }
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.title),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.blue,
          unselectedLabelColor: Colors.grey,
          tabs: const [Tab(text: "Lessons (Video)"), Tab(text: "Materials (Files)")],
        ),
      ),
      body: _isLoading ? const Center(child: CircularProgressIndicator()) : TabBarView(
        controller: _tabController,
        children: [ _buildLessonList(), _buildMaterialList() ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _tabController.index == 0 ? _addLessonDialog() : _uploadMaterial(),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildLessonList() {
    if (_lessons.isEmpty) return const Center(child: Text("No video lessons yet."));
    return ListView.builder(
      itemCount: _lessons.length,
      itemBuilder: (ctx, i) {
        final lesson = _lessons[i];
        final videoUrl = lesson['video'];
        final title = lesson['lName'];

        return ListTile(
          leading: const Icon(Icons.play_circle, color: Colors.blue, size: 40),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text("${lesson['duration']} min"),
          onTap: () {
            if (videoUrl == null || videoUrl.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid Video URL"), backgroundColor: Colors.red));
              return;
            }
            showModalBottomSheet(
              context: context,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
              builder: (BuildContext context) {
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const ListTile(title: Text('Video Playback Options', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
                        ListTile(
                          leading: const Icon(Icons.ondemand_video, color: Colors.indigo),
                          title: const Text('Play in App (Recommended)'),
                          onTap: () {
                            Navigator.pop(context); 
                            Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(videoUrl: videoUrl, title: title)));
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.open_in_browser, color: Colors.orange),
                          title: const Text('Stream in External Browser'),
                          subtitle: const Text('Play directly without downloading'),
                          onTap: () async {
                            Navigator.pop(context); 
                            final uri = Uri.parse(videoUrl.trim().replaceAll(' ', '%20'));
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            } else {
                              if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Could not launch external application")));
                            }
                          },
                        ),
                        // ✅ 新增：下載並使用系統播放器開啟 (會彈出您截圖中的系統選單)
                        ListTile(
                          leading: const Icon(Icons.download_for_offline, color: Colors.green),
                          title: const Text('Download & Open (System Player)'),
                          subtitle: const Text('Download video and choose an app to open it'),
                          onTap: () {
                            Navigator.pop(context);
                            // 確保檔名有 .mp4 後綴，讓系統能正確識別
                            String safeTitle = title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
                            String fileName = safeTitle.toLowerCase().endsWith('.mp4') ? safeTitle : '$safeTitle.mp4';
                            _downloadAndOpenFile(videoUrl, fileName);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildMaterialList() {
    if (_materials.isEmpty) return const Center(child: Text("No materials yet."));
    return ListView.builder(
      itemCount: _materials.length,
      itemBuilder: (ctx, i) {
        final file = _materials[i];
        final fileUrl = file['file_url']; 
        final fileName = file['original_name'] ?? 'File';

        return ListTile(
          leading: const Icon(Icons.description, color: Colors.orange, size: 40),
          title: Text(fileName, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(file['formatted_size'] ?? ''),
          trailing: const Icon(Icons.more_vert),
          onTap: () {
            if (fileUrl == null || fileUrl.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Invalid File URL"), backgroundColor: Colors.red));
              return;
            }

            showModalBottomSheet(
              context: context,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
              builder: (BuildContext context) {
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const ListTile(title: Text('File Options', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
                        ListTile(
                          leading: const Icon(Icons.download_rounded, color: Colors.blue),
                          title: const Text('Download & Open'),
                          subtitle: const Text('Download file and choose an app to open it'),
                          onTap: () {
                            Navigator.pop(context);
                            _downloadAndOpenFile(fileUrl, fileName);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
