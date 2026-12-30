import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const VideoDubberApp());
}

class VideoDubberApp extends StatelessWidget {
  const VideoDubberApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Video Dubber AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const DubbingHomePage(),
    );
  }
}

class DubbingHomePage extends StatefulWidget {
  const DubbingHomePage({super.key});

  @override
  State<DubbingHomePage> createState() => _DubbingHomePageState();
}

class _DubbingHomePageState extends State<DubbingHomePage> {
  final TextEditingController _urlController = TextEditingController();
  final String _backendUrl = 'https://video-dubber-backend.onrender.com';
  
  String _selectedGender = 'female';
  String _selectedMode = 'normal';
  bool _isProcessing = false;
  String _statusText = '';
  double _progress = 0.0;
  String? _jobId;
  String? _downloadedPath;
  Timer? _pollTimer;

  @override
  void dispose() {
    _urlController.dispose();
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _startDubbing() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      _showMessage('দয়া করে একটি সঠিক ভিডিও লিংক দিন।');
      return;
    }

    setState(() {
      _isProcessing = true;
      _statusText = 'সার্ভারের সাথে সংযোগ করা হচ্ছে... (প্রথমবার ৩০-৫০ সেকেন্ড লাগতে পারে)';
      _progress = 0.1;
      _downloadedPath = null;
    });

    try {
      final response = await http.post(
        Uri.parse('$_backendUrl/dub-video/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'video_url': url,
          'voice_gender': _selectedGender,
          'dubbing_mode': _selectedMode,
          'target_language': 'bn',
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _jobId = data['job_id'];
        _startPolling();
      } else {
        setState(() {
          _isProcessing = false;
          _statusText = 'ত্রুটি: সার্ভার থেকে সাড়া পাওয়া যায়নি (${response.statusCode})';
        });
      }
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _statusText = 'নেটওয়ার্ক সমস্যা: আবার চেষ্টা করুন।';
      });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (timer) async {
      if (_jobId == null) return;
      try {
        final res = await http.get(Uri.parse('$_backendUrl/job-status/$_jobId'));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final status = data['status'] ?? '';
          final step = data['current_step'] ?? 'প্রসেস হচ্ছে...';
          final prog = (data['progress'] ?? 0) / 100.0;

          setState(() {
            _statusText = step;
            _progress = prog > 0 ? prog : _progress;
          });

          if (status == 'completed') {
            timer.cancel();
            await _downloadVideo();
          } else if (status == 'failed') {
            timer.cancel();
            setState(() {
              _isProcessing = false;
              _statusText = 'ডাবিং ব্যর্থ হয়েছে: ${data['error'] ?? 'অজানা ত্রুটি'}';
            });
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _downloadVideo() async {
    setState(() {
      _statusText = 'বাংলা ডাব করা ভিডিও ফোনে সেভ হচ্ছে...';
      _progress = 0.95;
    });

    try {
      final res = await http.get(Uri.parse('$_backendUrl/download/$_jobId'));
      if (res.statusCode == 200) {
        Directory? dir = Directory('/storage/emulated/0/Download');
        if (!await dir.exists()) {
          dir = await getExternalStorageDirectory();
        }
        final filePath = '${dir!.path}/Dubbed_Bangla_${DateTime.now().millisecondsSinceEpoch}.mp4';
        final file = File(filePath);
        await file.writeAsBytes(res.bodyBytes);

        setState(() {
          _isProcessing = false;
          _progress = 1.0;
          _downloadedPath = filePath;
          _statusText = 'সফলভাবে ডাউনলোড সম্পন্ন হয়েছে!';
        });
      } else {
        setState(() {
          _isProcessing = false;
          _statusText = 'ভিডিও ডাউনলোড করা যায়নি।';
        });
      }
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _statusText = 'ফাইল সেভ করতে সমস্যা হয়েছে: $e';
      });
    }
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Video Dubber AI (বাংলা)'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'যেকোনো ভিডিওর লিংক দিন (YouTube, Facebook ইত্যাদি):',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _urlController,
              decoration: InputDecoration(
                hintText: 'https://youtube.com...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                prefixIcon: const Icon(Icons.link),
              ),
            ),
            const SizedBox(height: 20),
            const Text('ভয়েস নির্বাচন করুন:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'female', label: Text('মেয়ে কণ্ঠ'), icon: Icon(Icons.woman)),
                ButtonSegment(value: 'male', label: Text('ছেলে কণ্ঠ'), icon: Icon(Icons.man)),
              ],
              selected: {_selectedGender},
              onSelectionChanged: (val) => setState(() => _selectedGender = val.first),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isProcessing ? null : _startDubbing,
              icon: const Icon(Icons.translate),
              label: const Text('বাংলায় ডাবিং শুরু করুন', style: TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            if (_isProcessing || _statusText.isNotEmpty) ...[
              const SizedBox(height: 24),
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      if (_isProcessing) LinearProgressIndicator(value: _progress),
                      const SizedBox(height: 12),
                      Text(_statusText, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
                      if (_downloadedPath != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          'সেভ হয়েছে: $_downloadedPath',
                          style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ]
                    ],
                  ),
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }
}
