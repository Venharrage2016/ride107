import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/community_post.dart';
import '../../widgets/home/video_post_player.dart';

class FullscreenPostMediaScreen extends StatefulWidget {
  final CommunityPost post;
  final VoidCallback? onUpvoteChanged;
  final VoidCallback? onCommentTap;

  const FullscreenPostMediaScreen({
    super.key,
    required this.post,
    this.onUpvoteChanged,
    this.onCommentTap,
  });

  @override
  State<FullscreenPostMediaScreen> createState() => _FullscreenPostMediaScreenState();
}

class _FullscreenPostMediaScreenState extends State<FullscreenPostMediaScreen> {
  late CommunityPost _post;

  @override
  void initState() {
    super.initState();
    _post = widget.post;
  }

  String _getTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inDays > 365) {
      return '${(difference.inDays / 365).floor()}y ago';
    } else if (difference.inDays > 30) {
      return '${(difference.inDays / 30).floor()}mo ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isVideo = _post.postType == 'video';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _post.communityName.isNotEmpty ? _post.communityName : _post.authorUsername,
          style: GoogleFonts.manrope(
            color: Colors.white,
            fontSize: 14.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Media Area (Expanded so photo or video is displayed fullscreen)
            Expanded(
              child: Center(
                child: isVideo
                    ? VideoPostPlayer(
                        videoUrl: _post.imageUrl!,
                        autoPlay: true,
                        looping: true,
                      )
                    : InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.0,
                        child: Center(
                          child: Image.network(
                            _post.imageUrl!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Icon(
                                Icons.broken_image_rounded,
                                color: Colors.white70,
                                size: 64,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),

            // Post Context Bottom Sheet / Panel (Facebook / Reddit style)
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 280),
              decoration: const BoxDecoration(
                color: Color(0xFF152C22),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20.0)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Author & Community info
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF86CE90),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              _post.authorName.isNotEmpty
                                  ? _post.authorName[0].toUpperCase()
                                  : 'U',
                              style: GoogleFonts.manrope(
                                color: const Color(0xFF152C22),
                                fontWeight: FontWeight.bold,
                                fontSize: 14.0,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _post.communityName.isNotEmpty
                                    ? _post.communityName
                                    : _post.authorUsername,
                                style: GoogleFonts.manrope(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.0,
                                ),
                              ),
                              Text(
                                '${_post.authorUsername.isNotEmpty ? _post.authorUsername : _post.authorName} • ${_getTimeAgo(_post.createdAt)}',
                                style: GoogleFonts.manrope(
                                  color: Colors.white60,
                                  fontSize: 11.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Post Title
                    Text(
                      _post.title,
                      style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 15.0,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),

                    // Post Body Text (if any)
                    if (_post.bodyText != null && _post.bodyText!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _post.bodyText!,
                        style: GoogleFonts.manrope(
                          color: Colors.white70,
                          fontSize: 13.0,
                          height: 1.4,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Action Row (Upvotes, Comments)
                    Row(
                      children: [
                        // Upvote Pill
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              if (_post.isUpvoted) {
                                _post.isUpvoted = false;
                                _post.upvotes--;
                              } else {
                                _post.isUpvoted = true;
                                _post.upvotes++;
                              }
                            });
                            widget.onUpvoteChanged?.call();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                              vertical: 6.0,
                            ),
                            decoration: BoxDecoration(
                              color: _post.isUpvoted
                                  ? const Color(0xFF86CE90)
                                  : Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20.0),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 16.0,
                                  color: _post.isUpvoted
                                      ? const Color(0xFF152C22)
                                      : Colors.white,
                                ),
                                const SizedBox(width: 4.0),
                                Text(
                                  '${_post.upvotes}',
                                  style: GoogleFonts.manrope(
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.bold,
                                    color: _post.isUpvoted
                                        ? const Color(0xFF152C22)
                                        : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Comments Button
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(context);
                            widget.onCommentTap?.call();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                              vertical: 6.0,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20.0),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16.0,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6.0),
                                Text(
                                  '${_post.commentsCount} comments',
                                  style: GoogleFonts.manrope(
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
