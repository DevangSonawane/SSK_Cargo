import 'package:flutter/material.dart';

import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';

/// Title row used at the top of inner screens in both apps: back arrow,
/// 16 / 600 title, optional grey subtitle and trailing widgets. No card,
/// no coloured band, like the client app's pages.
class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing = const [],
    this.showBack = true,
  });

  final String title;
  final String? subtitle;

  /// Defaults to popping the current route.
  final VoidCallback? onBack;
  final List<Widget> trailing;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          if (showBack)
            // Pulled left so the arrow lines up with the page's 16 inset
            // while keeping a 48 tap target.
            Transform.translate(
              offset: const Offset(-12, 0),
              child: IconButton(
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: Icon(
                  AppIcons.arrow_back_rounded,
                  color: context.colors.textPrimary,
                ),
              ),
            ),
          Expanded(
            child: Transform.translate(
              offset: Offset(showBack ? -8 : 0, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.screenTitle(context),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(context),
                    ),
                ],
              ),
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}
