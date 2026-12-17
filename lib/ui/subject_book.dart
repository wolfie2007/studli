import 'package:flutter/material.dart';
import '../core/models.dart';
import 'design.dart';

class SubjectBook extends StatelessWidget {
  final Subject subject;
  final int position;
  final VoidCallback? onTap, onLongPress;
  final bool compact;
  const SubjectBook({
    super.key,
    required this.subject,
    this.position = 0,
    this.onTap,
    this.onLongPress,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) => book(context);
  Widget book(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(18) > 24;
    // The cover keeps its own palette in both themes (V1), so the label
    // colour is derived from the cover itself: ink cover -> paper label,
    // orange and paper covers -> ink label.
    final fg = subject.cover == 'ink' ? paper : ink;
    final asset = subject.cover == 'ink'
        ? 'screen-09a-3'
        : subject.cover == 'orange'
        ? 'screen-09a-4'
        : 'screen-09a-6';
    if (compact || large) {
      return PressScale(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 9,
          ),
          leading: large
              ? SketchIcon(Sketch.book, size: 28)
              : SizedBox(
                  width: 58,
                  height: 40,
                  child: StoryArt(
                    subject.cover == 'ink'
                        ? 'screen-09d-3'
                        : subject.cover == 'orange'
                        ? 'screen-09d-5'
                        : 'screen-09d-7',
                    fixedColors: true,
                  ),
                ),
          title: Text(
            subject.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '${countLabel(subject.count, 'material')}${subject.newCount > 0 ? ' · ${subject.newCount} new' : ''}',
          ),
          trailing: const SketchIcon(Sketch.arrow, size: 20),
          onTap: onTap,
          onLongPress: onLongPress,
        ),
      );
    }
    final long = subject.name.length > 31;
    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (long ? 78.0 : 64.0) * 338 / 62),
        child: Padding(
          padding: EdgeInsets.only(
            left: position.isOdd ? 6 : 0,
            right: position % 3 == 0 ? 4 : 0,
            bottom: 4,
          ),
          child: Semantics(
            button: onTap != null,
            label: '${subject.name}, ${countLabel(subject.count, 'material')}',
            excludeSemantics: true,
            onTap: onTap,
            onLongPress: onLongPress,
            hint: onLongPress == null ? null : 'Long press for subject actions',
            child: PressScale(
              lift: true,
              child: InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: long ? 78 : 64,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      StoryArt(asset, fixedColors: true),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(40, 8, 78, 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SubjectTitle(
                            id: onTap == null ? null : subject.id,
                            child: Text(
                              subject.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                height: 1.18,
                                letterSpacing: -.18,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 42,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: FadeThrough(
                            identity: subject.count,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${subject.count}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -.2,
                                    color: fg.withValues(alpha: .72),
                                  ),
                                ),
                                if (subject.newCount > 0)
                                  Text(
                                    'NEW',
                                    style: TextStyle(
                                      fontSize: 8,
                                      height: 1,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .2,
                                      color: fg,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
