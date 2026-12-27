import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

String? extractYouTubeVideoId(String? url) {
  if (url == null || url.isEmpty) return null;
  try {
    final uri = Uri.parse(url);
    if (uri.host.contains('youtu.be')) {
      if (uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.first;
      }
    } else if (uri.host.contains('youtube.com')) {
      if (uri.pathSegments.contains('watch')) {
        return uri.queryParameters['v'];
      } else if (uri.pathSegments.contains('embed') && uri.pathSegments.length > 1) {
        return uri.pathSegments[uri.pathSegments.indexOf('embed') + 1];
      } else if (uri.pathSegments.contains('shorts') && uri.pathSegments.length > 1) {
        return uri.pathSegments[uri.pathSegments.indexOf('shorts') + 1];
      }
    }
  } catch (_) {}
  return null;
}

class YouTubePreviewCard extends StatefulWidget {
  final String url;
  final VoidCallback? onTap;

  const YouTubePreviewCard({super.key, required this.url, this.onTap});

  @override
  State<YouTubePreviewCard> createState() => _YouTubePreviewCardState();
}

class _YouTubePreviewCardState extends State<YouTubePreviewCard> {
  String? _videoTitle;

  @override
  void initState() {
    super.initState();
    _fetchTitle();
  }

  Future<void> _fetchTitle() async {
    try {
      final response = await http.get(Uri.parse('https://www.youtube.com/oembed?url=${widget.url}&format=json'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _videoTitle = data['title'] as String?;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _videoTitle = 'YouTube Video';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final videoId = extractYouTubeVideoId(widget.url);
    final thumbnailUrl = videoId != null
        ? 'https://img.youtube.com/vi/$videoId/hqdefault.jpg'
        : '';

    return GestureDetector(
      onTap: widget.onTap ?? () async {
        final uri = Uri.parse(widget.url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFAFCFA),
          borderRadius: BorderRadius.circular(12.0),
          border: Border.all(color: const Color(0xFFE5EBE6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (videoId != null)
              Stack(
                alignment: Alignment.center,
                children: [
                  Image.network(
                    thumbnailUrl,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 140,
                      color: Colors.black12,
                      child: const Center(
                        child: Icon(Icons.videocam_rounded, size: 40, color: Colors.grey),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'youtube.com',
                    style: GoogleFonts.inter(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF75877C),
                    ),
                  ),
                  const SizedBox(height: 4.0),
                  Text(
                    _videoTitle ?? 'Loading video title...',
                    style: GoogleFonts.manrope(
                      fontSize: 14.0,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF152C22),
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget buildLinkPreviewWidget(String url, {VoidCallback? onTap}) {
  final videoId = extractYouTubeVideoId(url);
  if (videoId != null) {
    return YouTubePreviewCard(url: url, onTap: onTap);
  }

  // Standard non-YouTube link preview
  String domain = 'link';
  try {
    final uri = Uri.parse(url);
    domain = uri.host.isNotEmpty ? uri.host : 'link';
  } catch (_) {}

  return GestureDetector(
    onTap: onTap ?? () async {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    },
    child: Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFCFA),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0xFFE5EBE6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_rounded, color: Color(0xFF184938), size: 20),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  domain,
                  style: GoogleFonts.inter(
                    fontSize: 11.0,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF75877C),
                  ),
                ),
                const SizedBox(height: 2.0),
                Text(
                  url,
                  style: GoogleFonts.inter(
                    fontSize: 13.0,
                    color: const Color(0xFF184938),
                    decoration: TextDecoration.underline,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(Icons.open_in_new_rounded,
              color: Color(0xFF8A998E), size: 16),
        ],
      ),
    ),
  );
}
