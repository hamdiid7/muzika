/*
 *     Copyright (C) 2026 Muzika contributors
 *
 *     Muzika is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     Muzika is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/services.dart';
import 'package:muzika/screens/daily_story_page.dart';
import 'package:muzika/services/story_reminder.dart';
import 'package:muzika/widgets/muzika_logo.dart';
import 'package:muzika/widgets/shelf_arrows.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzika/screens/story_viewer_page.dart';
import 'package:muzika/services/deezer_catalog.dart' show deezerArtistPhoto;
import 'package:muzika/services/desktop_panels.dart';
import 'package:muzika/services/muzika_home.dart';
import 'package:muzika/utilities/image_size.dart';
import 'package:muzika/theme/muzika_tokens.dart';

/// The videos already watched as stories (their bubbles go grey).
final storiesSeen = ValueNotifier<Set<String>>({
  ...((Hive.box('settings').get('storiesSeen') as List?) ?? const []).map(
    (e) => '$e',
  ),
});

void markStorySeen(String videoId) {
  if (storiesSeen.value.contains(videoId)) return;
  final seen = {...storiesSeen.value, videoId};
  // The last few hundred are enough: older videos leave the lists.
  storiesSeen.value = seen.length > 300
      ? seen.skip(seen.length - 300).toSet()
      : seen;
  unawaited(
    Hive.box('settings').put('storiesSeen', storiesSeen.value.toList()),
  );
}

/// An artist's round photo (their page, the player); with the story ring
/// when they've put something out in the last four weeks ([artistStory]),
/// and then a tap opens that story. Grey once watched. Without a story a
/// tap does [onTap] (the player opens the artist). With no [image], the
/// artist's photo from Deezer.
class ArtistStoryAvatar extends StatefulWidget {
  const ArtistStoryAvatar({
    super.key,
    required this.name,
    this.image,
    this.size = 96,
    this.onTap,
  });

  final String name;
  final String? image;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ArtistStoryAvatar> createState() => _ArtistStoryAvatarState();
}

class _ArtistStoryAvatarState extends State<ArtistStoryAvatar> {
  late Future<HomeStory?> _story;
  late Future<String?> _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArtistStoryAvatar old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name || old.image != widget.image) _load();
  }

  void _load() {
    _story = artistStory(widget.name).catchError((_) => null);
    final image = widget.image;
    _photo = image != null && image.isNotEmpty
        ? Future.value(image)
        : deezerArtistPhoto(widget.name).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = widget.size;
    // Thinner ring on a small photo.
    final ringWidth = size < 50 ? 2.0 : 3.5;
    final gap = size < 50 ? 1.5 : 3.0;
    final photo = FutureBuilder<String?>(
      future: _photo,
      builder: (context, snapshot) {
        final url = snapshot.data;
        return ClipOval(
          child: url == null || url.isEmpty
              ? ColoredBox(
                  color: scheme.surfaceContainerHigh,
                  child: SizedBox(width: size, height: size),
                )
              : CachedNetworkImage(
                  imageUrl: sizedImageUrl(
                    url,
                    size * MediaQuery.devicePixelRatioOf(context),
                  ),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                ),
        );
      },
    );
    return FutureBuilder<HomeStory?>(
      future: _story,
      builder: (context, snapshot) {
        final story = snapshot.data;
        if (story == null) {
          return GestureDetector(
            onTap: widget.onTap,
            child: SizedBox(width: size, height: size, child: photo),
          );
        }
        return ValueListenableBuilder<Set<String>>(
          valueListenable: storiesSeen,
          builder: (context, seen, _) {
            final watched = seen.contains(story.video.id);
            return Tooltip(
              message: 'Story',
              child: GestureDetector(
                onTap: () {
                  // Home's own list when it's one of them, so the rest
                  // follow; else this one alone.
                  final all = pickedHomeStories;
                  final at = all.indexWhere(
                    (s) => s.video.id == story.video.id,
                  );
                  unawaited(
                    at >= 0
                        ? openStories(context, all, at)
                        : openStories(context, [story], 0),
                  );
                },
                child: Container(
                  width: size,
                  height: size,
                  padding: EdgeInsets.all(ringWidth),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: watched
                        ? null
                        : const LinearGradient(
                            begin: Alignment.bottomLeft,
                            end: Alignment.topRight,
                            colors: StoryRow._ring,
                          ),
                    border: watched
                        ? Border.all(color: scheme.outlineVariant, width: 1.5)
                        : null,
                  ),
                  child: Container(
                    padding: EdgeInsets.all(gap),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.surface,
                    ),
                    child: photo,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Everyone on a song (the player's "Rihanna, Drake"), as Instagram shows a
/// collab post: their round photos overlapping, each ringed when that
/// artist has a story. One artist: just their photo. Several: a tap lists
/// them in a sheet (a ringed photo plays the story, the name opens the
/// artist through [onArtist]).
class CollabArtistAvatars extends StatelessWidget {
  const CollabArtistAvatars({
    super.key,
    required this.names,
    required this.onArtist,
    this.size = 26,
  });

  final List<String> names;
  final void Function(String name) onArtist;
  final double size;

  /// "Rihanna, Drake & Future feat. Tems" → the four of them.
  static List<String> split(String artists) {
    final seen = <String>{};
    return [
      for (final n in artists.split(
        RegExp(r',|&| x | and | feat\.? | ft\.? ', caseSensitive: false),
      ))
        if (n.trim().isNotEmpty && seen.add(n.trim().toLowerCase())) n.trim(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shown = names.take(3).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    if (shown.length == 1) {
      return ArtistStoryAvatar(
        key: ValueKey(shown.first),
        name: shown.first,
        size: size,
        onTap: () => onArtist(shown.first),
      );
    }
    final step = size * 0.62;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _sheet(context),
      child: SizedBox(
        width: size + step * (shown.length - 1),
        height: size,
        child: AbsorbPointer(
          child: Stack(
            children: [
              // The last drawn first, so the first artist sits on top.
              for (var i = shown.length - 1; i >= 0; i--)
                Positioned(
                  left: step * i,
                  child: ArtistStoryAvatar(
                    key: ValueKey(shown[i]),
                    name: shown[i],
                    size: size,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sheet(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: !desktopPanels.value,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Artists on this song',
                style: muzikaHeading(18, color: scheme.onSurface),
              ),
            ),
            for (final name in names)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                // A ringed photo plays their story.
                leading: ArtistStoryAvatar(
                  key: ValueKey('sheet $name'),
                  name: name,
                  size: 44,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    onArtist(name);
                  },
                ),
                title: Text(
                  name,
                  style: muzikaBody(16, weight: 600, color: scheme.onSurface),
                ),
                trailing: Icon(
                  FluentIcons.chevron_right_24_regular,
                  color: scheme.onSurfaceVariant,
                ),
                onTap: () {
                  Navigator.of(sheet).pop();
                  onArtist(name);
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

/// Compact previews in the Home header and an expandable artist shelf.
class StoryRow extends StatelessWidget {
  const StoryRow({
    super.key,
    required this.future,
    required this.expanded,
    required this.dragProgress,
    required this.onToggle,
    required this.headerBuilder,
  });

  final Future<List<HomeStory>> future;
  final bool expanded;
  final ValueListenable<double?> dragProgress;
  final VoidCallback onToggle;
  final Widget Function(Widget previews) headerBuilder;

  static const headerBottomPadding = 4.0;
  static const _previewHeight = 48.0;
  static const _previewTop = 6.0;
  static const _previewStride = 18.0;
  static const _bubbleWidth = 74.0;
  static const _avatarSize = 70.0;
  static const _shelfGap = 12.0;
  static const _shelfTop = 8.0;

  static const _ring = [
    Color(0xFFFEDA75),
    Color(0xFFFA7E1E),
    Color(0xFFD62976),
    Color(0xFF962FBF),
  ];

  static String _photo(List<HomeStory> run) =>
      storyArtistPhotos[storyArtistKey(run.first)] ??
      run
          .map((s) => s.video.photo)
          .firstWhere(
            (photo) => photo.isNotEmpty && !photo.contains('i.ytimg.com'),
            orElse: () => run.first.video.photo,
          );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<HomeStory>>(
      future: future,
      builder: (context, snapshot) {
        final stories = snapshot.data ?? const <HomeStory>[];
        return ValueListenableBuilder<Set<String>>(
          valueListenable: storiesSeen,
          builder: (context, seen, _) {
            // The artists' runs, unwatched ones first (else as picked).
            final groups = <String, List<HomeStory>>{};
            for (final s in stories) {
              (groups[storyArtistKey(s)] ??= []).add(s);
            }
            bool watched(List<HomeStory> g) =>
                g.every((s) => seen.contains(s.video.id));
            final runs = [
              ...groups.values.where((g) => !watched(g)),
              ...groups.values.where(watched),
            ];
            if (runs.isEmpty) return headerBuilder(const _MuzikaBubble());
            final preview = runs.take(3).toList(growable: false);
            return ValueListenableBuilder<double?>(
              valueListenable: dragProgress,
              child: _artistShelf(context, runs, seen),
              builder: (context, drag, shelf) => TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: drag ?? (expanded ? 1.0 : 0.0)),
                duration:
                    drag != null || MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : Duration(milliseconds: expanded ? 240 : 190),
                curve: expanded ? Curves.easeOutCubic : Curves.easeInCubic,
                child: shelf,
                builder: (context, progress, shelf) {
                  final reveal = ((progress - 0.78) / 0.22).clamp(0.0, 1.0);
                  final interactive = expanded && progress == 1;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerBuilder(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _storyToggle(preview, seen, progress, reveal),
                            const _MuzikaBubble(),
                          ],
                        ),
                      ),
                      if (progress > 0)
                        ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: progress,
                            child: IgnorePointer(
                              ignoring: !interactive,
                              child: ExcludeSemantics(
                                excluding: !interactive,
                                child: Opacity(opacity: reveal, child: shelf),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _storyToggle(
    List<List<HomeStory>> preview,
    Set<String> seen,
    double progress,
    double reveal,
  ) {
    // The moving previews land on the first three shelf bubbles. The shelf
    // then takes over so its avatars keep their labels, counts, and buttons.
    final travel = (progress / 0.86).clamp(0.0, 1.0);
    const shelfY = _previewHeight + headerBottomPadding + _shelfTop;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Tooltip(
        message: expanded ? 'Collapse stories' : 'Expand stories',
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onToggle,
          child: SizedBox(
            width: 44 + _previewStride * (preview.length - 1) * (1 - progress),
            height: _previewHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (reveal > 0)
                  Positioned.fill(
                    child: Opacity(
                      opacity: reveal,
                      child: const Icon(FluentIcons.chevron_up_24_regular),
                    ),
                  ),
                if (reveal < 1)
                  for (var i = preview.length - 1; i >= 0; i--)
                    PositionedDirectional(
                      start:
                          _previewStride * i * (1 - travel) +
                          ((_bubbleWidth - _avatarSize) / 2 +
                                  (_bubbleWidth + _shelfGap) * i) *
                              travel,
                      top: _previewTop + (shelfY - _previewTop) * travel,
                      child: Opacity(
                        opacity: 1 - reveal,
                        child: _StoryPreview(
                          size: 36 + (_avatarSize - 36) * travel,
                          photo: _photo(preview[i]),
                          watched: preview[i].every(
                            (s) => seen.contains(s.video.id),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _artistShelf(
    BuildContext context,
    List<List<HomeStory>> runs,
    Set<String> seen,
  ) {
    final ordered = [for (final group in runs) ...group];
    Widget buildList(ScrollController? controller) => ListView.separated(
      controller: controller,
      primary: false,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: runs.length,
      separatorBuilder: (_, _) => const SizedBox(width: _shelfGap),
      itemBuilder: (context, i) {
        final run = runs[i];
        final unseen = run.indexWhere((s) => !seen.contains(s.video.id));
        return _Bubble(
          photo: _photo(run),
          label: run.first.video.artist,
          watched: unseen < 0,
          count: run.length,
          onTap: () => openStories(
            context,
            ordered,
            ordered.indexOf(run.first) + (unseen < 0 ? 0 : unseen),
          ),
        );
      },
    );
    return Padding(
      padding: const EdgeInsets.only(top: _shelfTop),
      child: SizedBox(
        height: 104,
        child: Theme.of(context).platform == TargetPlatform.windows
            ? ShelfArrows(pictureHeight: _avatarSize, builder: buildList)
            : buildList(null),
      ),
    );
  }
}

class _StoryPreview extends StatelessWidget {
  const _StoryPreview({
    this.photo = '',
    this.size = 36,
    required this.watched,
    this.child,
  });

  final String photo;
  final double size;
  final bool watched;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: watched ? scheme.outlineVariant : null,
        gradient: watched
            ? null
            : const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: StoryRow._ring,
              ),
        border: Border.all(color: scheme.surface),
      ),
      child: CircleAvatar(
        backgroundColor: scheme.surfaceContainerHigh,
        backgroundImage: photo.isEmpty
            ? null
            : CachedNetworkImageProvider(photo),
        child: child,
      ),
    );
  }
}

/// One round bubble of the row: a ringed photo, its name under it, and how
/// many stories it holds when more than one.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.photo,
    required this.label,
    required this.watched,
    required this.onTap,
    this.count = 1,
  });

  final String photo;
  final String label;
  final bool watched;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(40),
      onTap: onTap,
      child: SizedBox(
        width: StoryRow._bubbleWidth,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: StoryRow._avatarSize,
                  height: StoryRow._avatarSize,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: watched
                        ? null
                        : const LinearGradient(
                            begin: Alignment.bottomLeft,
                            end: Alignment.topRight,
                            colors: StoryRow._ring,
                          ),
                    border: watched
                        ? Border.all(color: scheme.outlineVariant, width: 1.5)
                        : null,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.surface,
                    ),
                    child: CircleAvatar(
                      backgroundColor: scheme.surfaceContainerHigh,
                      backgroundImage: photo.isEmpty
                          ? null
                          : CachedNetworkImageProvider(photo),
                    ),
                  ),
                ),
                if (count > 1)
                  Positioned(
                    right: -2,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: watched
                            ? scheme.surfaceContainerHighest
                            : const Color(0xFFD62976),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: Text(
                        '$count',
                        style: muzikaBody(
                          11,
                          weight: 700,
                          color: watched ? scheme.onSurface : Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: muzikaBody(
                12,
                color: watched ? scheme.onSurfaceVariant : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Muzika's own story beside the artist previews: "Your day", today's day in music,
/// from 9 pm (once something was played). Ringed until watched; a tap
/// plays it. Not there the rest of the day.
class _MuzikaBubble extends StatefulWidget {
  const _MuzikaBubble();

  @override
  State<_MuzikaBubble> createState() => _MuzikaBubbleState();
}

class _MuzikaBubbleState extends State<_MuzikaBubble> {
  Timer? _clock;
  bool _ready = StoryReminder.isReady;
  bool _there = StoryReminder.isAvailable;

  @override
  void initState() {
    super.initState();
    // 9 pm can arrive while Home is open.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _update());
    StoryReminder.seen.addListener(_update);
    StoryReminder.openRequested.addListener(_openFromNotification);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openFromNotification(),
    );
  }

  @override
  void dispose() {
    _clock?.cancel();
    StoryReminder.seen.removeListener(_update);
    StoryReminder.openRequested.removeListener(_openFromNotification);
    super.dispose();
  }

  void _update() {
    final ready = StoryReminder.isReady;
    final there = StoryReminder.isAvailable;
    if (mounted && (ready != _ready || there != _there)) {
      setState(() {
        _ready = ready;
        _there = there;
      });
    }
  }

  void _openFromNotification() {
    if (!mounted || !StoryReminder.openRequested.value) return;
    StoryReminder.openRequested.value = false;
    _openStory();
  }

  void _openStory() {
    StoryReminder.markSeen();
    unawaited(openDailyStory(context));
  }

  @override
  Widget build(BuildContext context) {
    if (!_there) return const SizedBox.shrink();
    return Tooltip(
      message: 'Your day',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _openStory,
        child: SizedBox(
          width: 44,
          height: 48,
          child: Center(
            child: _StoryPreview(
              watched: !_ready,
              child: const CircleAvatar(
                backgroundColor: Color(0xFF191919),
                child: MuzikaLogo(height: 14, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
