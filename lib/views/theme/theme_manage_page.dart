import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/theme/theme_editor_page.dart';
import 'package:sse_market_x/views/theme/theme_repository_page.dart';
import 'package:sse_market_x/views/theme/theme_widgets.dart';

/// 主题管理：当前主题、首页风格、我的主题（创建/应用/编辑/公开/分享/删除）、
/// 主题仓库入口与分享码导入。
class ThemeManagePage extends StatefulWidget {
  final ApiService apiService;

  const ThemeManagePage({super.key, required this.apiService});

  @override
  State<ThemeManagePage> createState() => _ThemeManagePageState();
}

class _ThemeManagePageState extends State<ThemeManagePage> {
  final SkinService _skinService = SkinService();
  List<UserSkin> _skins = <UserSkin>[];
  bool _loading = true;
  bool _loggedIn = false;
  String _busyKey = '';

  @override
  void initState() {
    super.initState();
    _loggedIn = StorageService().isLoggedIn;
    _skinService.addListener(_onSkinChanged);
    if (_loggedIn) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _skinService.removeListener(_onSkinChanged);
    super.dispose();
  }

  void _onSkinChanged() {
    if (mounted) setState(() {});
  }

  bool _isActive(UserSkin skin) =>
      _skinService.activeCustomSkin?.skinID == skin.skinID;

  Future<void> _load() async {
    if (!_loggedIn) return;
    setState(() => _loading = true);
    final skins = await widget.apiService.fetchMySkins();
    if (!mounted) return;
    setState(() {
      _skins = skins;
      _loading = false;
    });
  }

  Future<void> _runAction(String key, Future<void> Function() action) async {
    if (_busyKey.isNotEmpty) return;
    setState(() => _busyKey = key);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyKey = '');
    }
  }

  Future<void> _clearTheme() {
    return _runAction('clear', () async {
      final res = await _skinService.clearTheme();
      if (!mounted) return;
      SnackBarHelper.show(
        context,
        res.ok
            ? (res.msg.isNotEmpty ? res.msg : '已恢复默认主题')
            : (res.msg.isNotEmpty ? res.msg : '操作失败'),
      );
    });
  }

  Future<void> _selectHomeStyle(HomeStyle style) async {
    if (_busyKey.isNotEmpty) return;
    final res = await _skinService.setHomeStyle(style);
    if (!mounted) return;
    if (!res.ok) {
      SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '切换失败');
    }
  }

  Future<void> _toggleUse(UserSkin skin) {
    return _runAction('use-${skin.skinID}', () async {
      final active = _isActive(skin);
      final res = active
          ? await _skinService.clearTheme()
          : await _skinService.applyTheme(skin);
      if (!mounted) return;
      final fallback = active ? '已取消使用主题' : '已应用主题';
      SnackBarHelper.show(
        context,
        res.ok
            ? (res.msg.isNotEmpty ? res.msg : fallback)
            : (res.msg.isNotEmpty ? res.msg : '操作失败'),
      );
    });
  }

  Future<void> _openEditor([UserSkin? existing]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ThemeEditorPage(
          apiService: widget.apiService,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _toggleVisibility(UserSkin skin) {
    return _runAction('vis-${skin.skinID}', () async {
      final res = await widget.apiService
          .setUserSkinVisibility(skin.skinID, !skin.isPublic);
      if (!mounted) return;
      final fallback = skin.isPublic ? '已设为私密' : '已公开';
      SnackBarHelper.show(
        context,
        res.ok
            ? (res.msg.isNotEmpty ? res.msg : fallback)
            : (res.msg.isNotEmpty ? res.msg : '更新失败'),
      );
      if (res.ok) await _load();
    });
  }

  Future<void> _deleteSkin(UserSkin skin) async {
    final label = skin.name.isNotEmpty ? skin.name : '#${skin.skinID}';
    final confirm = await showCustomDialog(
      context: context,
      title: '删除主题',
      content: '确定要删除「$label」吗？此操作不可撤销。',
      cancelText: '取消',
      confirmText: '删除',
      confirmColor: AppColors.error,
    );
    if (confirm != true || !mounted) return;
    await _runAction('del-${skin.skinID}', () async {
      final wasActive = _isActive(skin);
      final res = await widget.apiService.deleteUserSkin(skin.skinID);
      if (!mounted) return;
      if (res.ok) {
        if (wasActive) {
          await _skinService.clearTheme();
          if (!mounted) return;
        }
        SnackBarHelper.show(
          context,
          res.msg.isNotEmpty ? res.msg : '已删除',
        );
        await _load();
      } else {
        SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '删除失败');
      }
    });
  }

  Future<void> _removeSkin(UserSkin skin) {
    return _runAction('rm-${skin.skinID}', () async {
      final wasActive = _isActive(skin);
      final res = await widget.apiService.removeUserSkin(skin.skinID);
      if (!mounted) return;
      if (res.ok) {
        if (wasActive) {
          await _skinService.clearTheme();
          if (!mounted) return;
        }
        SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '已移除');
        await _load();
      } else {
        SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '移除失败');
      }
    });
  }

  Future<void> _showShareDialog(UserSkin skin) async {
    final token = skin.shareToken.trim();
    if (token.isEmpty) {
      SnackBarHelper.show(context, '该主题暂无可用的分享码');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: dialogContext.surfaceColor,
          title: Text(
            '分享主题',
            style: TextStyle(color: dialogContext.textPrimaryColor),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '好友可在「主题管理 → 分享码导入」中输入下面的分享码添加主题。',
                style: TextStyle(
                  fontSize: 12,
                  color: dialogContext.textSecondaryColor,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: dialogContext.backgroundColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  token,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: dialogContext.textPrimaryColor,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
            ElevatedButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: token));
                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();
                if (mounted) SnackBarHelper.show(context, '分享码已复制');
              },
              child: const Text('复制'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _importByToken() async {
    final controller = TextEditingController();
    var submitting = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: dialogContext.surfaceColor,
              title: Text(
                '分享码导入',
                style: TextStyle(color: dialogContext.textPrimaryColor),
              ),
              content: TextField(
                controller: controller,
                decoration: const InputDecoration(hintText: '粘贴分享码或分享链接'),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          var token = controller.text.trim();
                          if (token.isEmpty) {
                            SnackBarHelper.show(dialogContext, '请输入分享码');
                            return;
                          }
                          final match =
                              RegExp(r'addSkin=([^&\s]+)').firstMatch(token);
                          if (match != null) {
                            token = Uri.decodeComponent(match.group(1)!);
                          }
                          setDialogState(() => submitting = true);
                          final res =
                              await widget.apiService.addUserSkinByToken(token);
                          if (!mounted || !dialogContext.mounted) return;
                          if (res.ok) {
                            Navigator.of(dialogContext).pop(true);
                            SnackBarHelper.show(
                              context,
                              res.msg.isNotEmpty ? res.msg : '已添加到我的主题',
                            );
                          } else {
                            setDialogState(() => submitting = false);
                            SnackBarHelper.show(
                              context,
                              res.msg.isNotEmpty ? res.msg : '导入失败',
                            );
                          }
                        },
                  child: Text(submitting ? '导入中…' : '导入'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (ok == true && mounted) await _load();
  }

  Future<void> _openRepository() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ThemeRepositoryPage(apiService: widget.apiService),
      ),
    );
    if (_loggedIn && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.backgroundColor,
      appBar: AppBar(
        backgroundColor: context.surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          '主题管理',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: context.textPrimaryColor,
          ),
        ),
        centerTitle: false,
        titleSpacing: 0,
        actions: [
          if (_loggedIn)
            IconButton(
              icon: Icon(Icons.refresh, color: context.textSecondaryColor),
              tooltip: '刷新',
              onPressed: _loading ? null : _load,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _buildCurrentThemeCard(),
            const ThemeSectionTitle(title: '首页风格'),
            _buildHomeStyleSelector(),
            ThemeSectionTitle(
              title: '我的主题',
              trailing: _loggedIn
                  ? SizedBox(
                      height: 30,
                      child: ElevatedButton.icon(
                        onPressed:
                            _busyKey.isEmpty ? () => _openEditor() : null,
                        icon: const Icon(Icons.add, size: 15),
                        label: const Text('新建主题',
                            style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.accentColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    )
                  : null,
            ),
            ..._buildMyThemes(),
            const ThemeSectionTitle(title: '发现主题'),
            _buildDiscoveryTiles(),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentThemeCard() {
    final active = _skinService.activeCustomSkin;
    final spec = _skinService.activeThemeSpec;
    final style = _skinService.homeStyle;
    final name =
        active?.name.isNotEmpty == true ? active!.name : '默认主题';
    return ThemeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '当前主题',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (active != null)
                TextButton(
                  onPressed: _busyKey.isEmpty ? _clearTheme : null,
                  child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              PaletteDots(light: spec.light, dark: spec.dark),
              const SizedBox(width: 10),
              ThemePill(text: style.label, color: context.accentColor),
              const SizedBox(width: 8),
              Text(
                '圆角 ${spec.cardRadius.round()}',
                style: TextStyle(
                  fontSize: 12,
                  color: context.textSecondaryColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHomeStyleSelector() {
    final current = _skinService.homeStyle;
    return Row(
      children: [
        for (final style in HomeStyle.values) ...[
          Expanded(child: _styleOption(style, style == current)),
          if (style != HomeStyle.values.last) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _styleOption(HomeStyle style, bool selected) {
    final icon = style == HomeStyle.minimal
        ? Icons.view_agenda_outlined
        : Icons.grid_view_rounded;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _busyKey.isEmpty ? () => _selectHomeStyle(style) : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? context.accentColor.withValues(alpha: 0.12)
                : context.surfaceColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? context.accentColor
                  : context.dividerColor.withValues(alpha: 0.5),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? context.accentColor
                    : context.textSecondaryColor,
              ),
              const SizedBox(width: 6),
              Text(
                style.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? context.accentColor
                      : context.textPrimaryColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildMyThemes() {
    if (!_loggedIn) {
      return [
        ThemeCard(
          child: Text(
            '登录后可创建、管理自己的主题，并从主题仓库添加更多主题。',
            style: TextStyle(
              fontSize: 12,
              color: context.textSecondaryColor,
              height: 1.5,
            ),
          ),
        ),
      ];
    }
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_skins.isEmpty) {
      return [
        ThemeCard(
          child: Center(
            child: Text(
              '还没有主题，点击「新建主题」创建第一套吧',
              style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
            ),
          ),
        ),
      ];
    }
    return [for (final skin in _skins) _buildMySkinCard(skin)];
  }

  Widget _buildMySkinCard(UserSkin skin) {
    final active = _isActive(skin);
    final busy = _busyKey.isNotEmpty;
    final name = skin.name.isNotEmpty ? skin.name : '#${skin.skinID}';
    return ThemeCard(
      margin: const EdgeInsets.only(bottom: 10),
      borderColor: active ? context.accentColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedImage(
                  imageUrl: skin.mobileUrl,
                  width: 62,
                  height: 82,
                  fit: BoxFit.cover,
                  category: CacheCategory.other,
                  errorWidget: const ThemeImagePlaceholder(
                    width: 62,
                    height: 82,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: context.textPrimaryColor,
                            ),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 6),
                          ThemePill(text: '使用中', color: context.accentColor),
                        ],
                      ],
                    ),
                    if (skin.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        skin.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.textSecondaryColor,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ThemePill(
                          text: skin.spec.style.label,
                          color: context.accentColor,
                        ),
                        if (skin.isOwner)
                          ThemePill(
                            text: skin.isPublic ? '公开' : '私密',
                            color: skin.isPublic
                                ? AppColors.secondary
                                : context.textSecondaryColor,
                          )
                        else if (skin.ownerName.isNotEmpty)
                          ThemePill(
                            text: '来自 ${skin.ownerName}',
                            color: context.textSecondaryColor,
                          ),
                        PaletteDots(
                          light: skin.spec.light,
                          dark: skin.spec.dark,
                          size: 10,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ThemeActionButton(
                label: active ? '取消使用' : '应用',
                primary: !active,
                onTap: busy ? null : () => _toggleUse(skin),
              ),
              if (skin.isOwner)
                ThemeActionButton(
                  label: '编辑',
                  onTap: busy ? null : () => _openEditor(skin),
                ),
              if (skin.isOwner) _publicToggle(skin, busy),
              if (skin.isPublic)
                ThemeActionButton(
                  label: '分享',
                  onTap: busy ? null : () => _showShareDialog(skin),
                ),
              if (skin.isOwner)
                ThemeActionButton(
                  label: '删除',
                  danger: true,
                  onTap: busy ? null : () => _deleteSkin(skin),
                )
              else
                ThemeActionButton(
                  label: '从我的主题移除',
                  danger: true,
                  onTap: busy ? null : () => _removeSkin(skin),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _publicToggle(UserSkin skin, bool busy) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '公开',
          style: TextStyle(fontSize: 12, color: context.textSecondaryColor),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: busy ? null : () => _toggleVisibility(skin),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 38,
            height: 22,
            padding: const EdgeInsets.all(2),
            alignment:
                skin.isPublic ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: skin.isPublic
                  ? context.accentColor
                  : context.dividerColor.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDiscoveryTiles() {
    return ThemeCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _navTile(
            icon: Icons.storefront_outlined,
            title: '主题仓库',
            subtitle: '发现公开分享的主题，一键添加并使用',
            onTap: _openRepository,
          ),
          Divider(
            height: 1,
            indent: 48,
            color: context.dividerColor.withValues(alpha: 0.5),
          ),
          _navTile(
            icon: Icons.qr_code_2_rounded,
            title: '分享码导入',
            subtitle: '输入好友分享的分享码添加主题',
            onTap: _loggedIn ? _importByToken : null,
          ),
        ],
      ),
    );
  }

  Widget _navTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: context.accentColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.textPrimaryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.textTertiaryColor,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: context.textTertiaryColor,
            ),
          ],
        ),
      ),
    );
  }
}
