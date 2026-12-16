import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/skins/skin_service.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

/// 我的自定义皮肤库（对齐 web `CustomSkinLibrary.vue`）。
///
/// 支持：查看我的皮肤、创建（桌面/手机双图）、公开/私密切换、分享链接复制、
/// 删除/移除、搜索公开皮肤并添加、通过分享码添加、应用/取消自定义皮肤。
class SkinLibraryPage extends StatefulWidget {
  final ApiService apiService;

  const SkinLibraryPage({super.key, required this.apiService});

  @override
  State<SkinLibraryPage> createState() => _SkinLibraryPageState();
}

class _SkinLibraryPageState extends State<SkinLibraryPage> {
  final SkinService _skinService = SkinService();
  List<UserSkin> _skins = <UserSkin>[];
  bool _loading = true;
  String _busyKey = '';

  @override
  void initState() {
    super.initState();
    _skinService.addListener(_onSkinChanged);
    _load();
  }

  @override
  void dispose() {
    _skinService.removeListener(_onSkinChanged);
    super.dispose();
  }

  void _onSkinChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final skins = await widget.apiService.fetchMySkins();
    if (!mounted) return;
    setState(() {
      _skins = skins;
      _loading = false;
    });
  }

  Future<void> _applySkin(UserSkin skin) async {
    _skinService.setActiveCustomSkin(skin.toActive());
    final res = await _skinService.updatePrefs(
      _skinService.prefs.copyWith(
        customSkinId: skin.skinID,
        backgroundEnabled: true,
      ),
    );
    if (!mounted) return;
    SnackBarHelper.show(
      context,
      res.ok ? '已应用皮肤：${skin.name.isNotEmpty ? skin.name : '#${skin.skinID}'}' : res.msg,
    );
  }

  Future<void> _clearCustomSkin() async {
    final res = await _skinService.updatePrefs(
      _skinService.prefs.copyWith(customSkinId: 0),
    );
    if (!mounted) return;
    SnackBarHelper.show(context, res.ok ? '已取消使用自定义皮肤' : res.msg);
  }

  Future<void> _runSkinAction(String key, Future<void> Function() action) async {
    if (_busyKey.isNotEmpty) return;
    setState(() => _busyKey = key);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busyKey = '');
    }
  }

  Future<void> _toggleVisibility(UserSkin skin) {
    return _runSkinAction('vis-${skin.skinID}', () async {
      final res = await widget.apiService
          .setUserSkinVisibility(skin.skinID, !skin.isPublic);
      if (!mounted) return;
      SnackBarHelper.show(context, res.ok ? (res.msg.isNotEmpty ? res.msg : '已更新') : res.msg);
      if (res.ok) await _load();
    });
  }

  Future<void> _deleteSkin(UserSkin skin) async {
    final confirm = await showCustomDialog(
      context: context,
      title: '删除皮肤',
      content: '确定要删除「${skin.name.isNotEmpty ? skin.name : '#${skin.skinID}'}」吗？此操作不可撤销。',
      cancelText: '取消',
      confirmText: '删除',
      confirmColor: AppColors.error,
    );
    if (confirm != true || !mounted) return;
    await _runSkinAction('del-${skin.skinID}', () async {
      if (_skinService.prefs.customSkinId == skin.skinID) {
        await _skinService.updatePrefs(
          _skinService.prefs.copyWith(customSkinId: 0),
        );
      }
      final res = await widget.apiService.deleteUserSkin(skin.skinID);
      if (!mounted) return;
      SnackBarHelper.show(context, res.ok ? (res.msg.isNotEmpty ? res.msg : '已删除') : res.msg);
      if (res.ok) await _load();
    });
  }

  Future<void> _removeSkin(UserSkin skin) {
    return _runSkinAction('rm-${skin.skinID}', () async {
      if (_skinService.prefs.customSkinId == skin.skinID) {
        await _skinService.updatePrefs(
          _skinService.prefs.copyWith(customSkinId: 0),
        );
      }
      final res = await widget.apiService.removeUserSkin(skin.skinID);
      if (!mounted) return;
      SnackBarHelper.show(context, res.ok ? (res.msg.isNotEmpty ? res.msg : '已移除') : res.msg);
      if (res.ok) await _load();
    });
  }

  Future<void> _copyShareLink(UserSkin skin) async {
    final token = skin.shareToken.trim();
    if (token.isEmpty) {
      SnackBarHelper.show(context, '该皮肤暂无可用的分享链接');
      return;
    }
    final link =
        'https://ssemarket.cn/new/?addSkin=${Uri.encodeComponent(token)}';
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    SnackBarHelper.show(context, '分享链接已复制到剪贴板');
  }

  Future<String?> _pickAndUpload() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 85,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final name = file.name.isNotEmpty ? file.name : 'skin_image.jpg';
    final url = await widget.apiService.uploadPhoto(bytes, name);
    final trimmed = (url ?? '').trim();
    if (trimmed.isEmpty) return '';
    return trimmed;
  }

  Future<void> _openCreateDialog() async {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    var desktopUrl = '';
    var mobileUrl = '';
    var uploadingDesktop = false;
    var uploadingMobile = false;
    var submitting = false;

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text('创建皮肤',
                  style: TextStyle(color: context.textPrimaryColor)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      maxLength: 20,
                      decoration: const InputDecoration(
                        labelText: '皮肤名称',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: descController,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: '描述（可选）',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _uploadRow(
                      label: '桌面背景',
                      url: desktopUrl,
                      busy: uploadingDesktop,
                      onPick: () async {
                        setDialogState(() => uploadingDesktop = true);
                        final url = await _pickAndUpload();
                        if (!mounted) return;
                        setDialogState(() {
                          uploadingDesktop = false;
                          if (url != null && url.isNotEmpty) desktopUrl = url;
                        });
                        if (url != null && url.isEmpty) {
                          SnackBarHelper.show(context, '上传失败，请稍后重试');
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _uploadRow(
                      label: '手机背景',
                      url: mobileUrl,
                      busy: uploadingMobile,
                      onPick: () async {
                        setDialogState(() => uploadingMobile = true);
                        final url = await _pickAndUpload();
                        if (!mounted) return;
                        setDialogState(() {
                          uploadingMobile = false;
                          if (url != null && url.isNotEmpty) mobileUrl = url;
                        });
                        if (url != null && url.isEmpty) {
                          SnackBarHelper.show(context, '上传失败，请稍后重试');
                        }
                      },
                    ),
                  ],
                ),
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
                          final name = nameController.text.trim();
                          if (name.isEmpty) {
                            SnackBarHelper.show(context, '请填写皮肤名称');
                            return;
                          }
                          if (desktopUrl.isEmpty || mobileUrl.isEmpty) {
                            SnackBarHelper.show(context, '请上传桌面和手机背景图');
                            return;
                          }
                          setDialogState(() => submitting = true);
                          final res = await widget.apiService.createUserSkin(
                            name: name,
                            description: descController.text.trim(),
                            desktopUrl: desktopUrl,
                            mobileUrl: mobileUrl,
                          );
                          if (!mounted) return;
                          if (res.ok) {
                            Navigator.of(dialogContext).pop(true);
                            SnackBarHelper.show(
                                context, res.msg.isNotEmpty ? res.msg : '自定义皮肤已创建');
                          } else {
                            setDialogState(() => submitting = false);
                            SnackBarHelper.show(context, res.msg);
                          }
                        },
                  child: Text(submitting ? '创建中…' : '创建'),
                ),
              ],
            );
          },
        );
      },
    );
    nameController.dispose();
    descController.dispose();
    if (created == true) _load();
  }

  Widget _uploadRow({
    required String label,
    required String url,
    required bool busy,
    required VoidCallback onPick,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            url.isEmpty ? '$label：未上传' : '$label：已上传',
            style: TextStyle(
              fontSize: 12,
              color: url.isEmpty
                  ? context.textSecondaryColor
                  : context.accentColor,
            ),
          ),
        ),
        SizedBox(
          height: 30,
          child: OutlinedButton(
            onPressed: busy ? null : onPick,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(busy ? '上传中…' : (url.isEmpty ? '上传' : '更换'),
                style: const TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }

  Future<void> _openSearchDialog() async {
    final keywordController = TextEditingController();
    List<UserSkin> results = <UserSkin>[];
    var searching = false;
    var searched = false;
    String addingKey = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.surfaceColor,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            Future<void> doSearch() async {
              final kw = keywordController.text.trim();
              if (kw.isEmpty) return;
              setSheetState(() => searching = true);
              final list =
                  await widget.apiService.searchUserSkins(kw, limit: 24);
              if (!mounted) return;
              setSheetState(() {
                results = list;
                searching = false;
                searched = true;
              });
            }

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(sheetContext).size.height * 0.72,
                child: Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Row(
                          children: [
                            Text(
                              '搜索公开皮肤',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: context.textPrimaryColor,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(),
                              icon: Icon(Icons.close,
                                  size: 20, color: context.textSecondaryColor),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: keywordController,
                                decoration: const InputDecoration(
                                  hintText: '输入皮肤名称或描述关键字',
                                  isDense: true,
                                ),
                                textInputAction: TextInputAction.search,
                                onSubmitted: (_) => doSearch(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: searching ? null : doSearch,
                              child: Text(searching ? '搜索中…' : '搜索'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            if (searched && results.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    '没有找到公开皮肤',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: context.textSecondaryColor),
                                  ),
                                ),
                              ),
                            for (final skin in results) _buildSkinCard(skin,
                                fromSearch: true,
                                addingKey: addingKey,
                                onAdd: () async {
                              setSheetState(() => addingKey = 'add-${skin.skinID}');
                              final res = await widget.apiService
                                  .addUserSkin(skin.skinID);
                              if (!mounted) return;
                              setSheetState(() => addingKey = '');
                              SnackBarHelper.show(
                                context,
                                res.ok ? (res.msg.isNotEmpty ? res.msg : '已添加') : res.msg,
                              );
                              if (res.ok) {
                                _load();
                                setSheetState(() {
                                  results = results
                                      .map((s) => s.skinID == skin.skinID
                                          ? (res.skin ?? s)
                                          : s)
                                      .toList();
                                });
                              }
                            }),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    keywordController.dispose();
    _load();
  }

  Future<void> _openTokenDialog() async {
    final tokenController = TextEditingController();
    var submitting = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text('通过分享码添加皮肤',
                  style: TextStyle(color: context.textPrimaryColor)),
              content: TextField(
                controller: tokenController,
                decoration: const InputDecoration(hintText: '粘贴皮肤分享码或链接'),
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
                          var token = tokenController.text.trim();
                          if (token.isEmpty) {
                            SnackBarHelper.show(context, '请输入分享码');
                            return;
                          }
                          final match =
                              RegExp(r'addSkin=([^&\s]+)').firstMatch(token);
                          if (match != null) {
                            token = Uri.decodeComponent(match.group(1)!);
                          }
                          setDialogState(() => submitting = true);
                          final res = await widget.apiService
                              .addUserSkinByToken(token);
                          if (!mounted) return;
                          if (res.ok) {
                            Navigator.of(dialogContext).pop(true);
                            SnackBarHelper.show(
                                context, res.msg.isNotEmpty ? res.msg : '已添加到皮肤库');
                          } else {
                            setDialogState(() => submitting = false);
                            SnackBarHelper.show(context, res.msg);
                          }
                        },
                  child: Text(submitting ? '添加中…' : '添加'),
                ),
              ],
            );
          },
        );
      },
    );
    tokenController.dispose();
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final activeCustomId = _skinService.prefs.customSkinId;
    final activeCustom = _skinService.activeCustomSkin;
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
          '我的皮肤',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: context.textPrimaryColor,
          ),
        ),
        centerTitle: false,
        titleSpacing: 0,
        actions: [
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              '自定义皮肤：上传桌面/手机两张背景图，公开后可在皮肤库被搜索和通过分享链接添加。',
              style: TextStyle(
                fontSize: 12,
                color: context.textSecondaryColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.surfaceColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      activeCustomId > 0
                          ? '当前使用自定义皮肤：${activeCustom?.name.isNotEmpty == true ? activeCustom!.name : '#$activeCustomId'}'
                          : '当前未使用自定义皮肤',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ),
                  if (activeCustomId > 0)
                    TextButton(
                      onPressed: _clearCustomSkin,
                      child: const Text('取消使用', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: _openCreateDialog,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('创建皮肤', style: TextStyle(fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.accentColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _openSearchDialog,
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('搜索公开皮肤', style: TextStyle(fontSize: 13)),
                ),
                OutlinedButton.icon(
                  onPressed: _openTokenDialog,
                  icon: const Icon(Icons.link, size: 16),
                  label: const Text('分享码添加', style: TextStyle(fontSize: 13)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_skins.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    '皮肤库还是空的，创建一个或搜索公开皮肤吧',
                    style: TextStyle(
                        fontSize: 13, color: context.textSecondaryColor),
                  ),
                ),
              )
            else
              for (final skin in _skins)
                _buildSkinCard(
                  skin,
                  activeCustomId: activeCustomId,
                  fromSearch: false,
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkinCard(
    UserSkin skin, {
    bool fromSearch = false,
    int activeCustomId = 0,
    String addingKey = '',
    VoidCallback? onAdd,
  }) {
    final isActive = fromSearch ? false : activeCustomId == skin.skinID;
    final busy = _busyKey.isNotEmpty || addingKey.isNotEmpty;
    final owned = skin.isOwner || fromSearch;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: isActive
            ? Border.all(color: context.accentColor, width: 1.5)
            : Border.all(color: context.dividerColor.withOpacity(0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedImage(
              imageUrl: skin.desktopUrl,
              fit: BoxFit.cover,
              category: CacheCategory.other,
              errorWidget: Container(
                color: context.backgroundColor,
                alignment: Alignment.center,
                child: Icon(Icons.image_not_supported_outlined,
                    color: context.textTertiaryColor),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        skin.name.isNotEmpty ? skin.name : '#${skin.skinID}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.textPrimaryColor,
                        ),
                      ),
                    ),
                    if (skin.isPublic)
                      _pill('公开', context.accentColor)
                    else
                      _pill('私密', context.textSecondaryColor),
                    if (isActive) ...[
                      const SizedBox(width: 6),
                      _pill('使用中', context.accentColor),
                    ],
                  ],
                ),
                if (skin.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    skin.description,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.textSecondaryColor,
                      height: 1.4,
                    ),
                  ),
                ],
                if (!skin.isOwner && skin.ownerName.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '作者：${skin.ownerName}',
                    style: TextStyle(
                      fontSize: 11,
                      color: context.textTertiaryColor,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (fromSearch)
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: ElevatedButton(
                      onPressed: (busy || skin.inLibrary) ? null : onAdd,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.accentColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                      ),
                      child: Text(
                        skin.inLibrary ? '已在皮肤库' : '添加到皮肤库',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!isActive)
                        _actionButton(
                          label: '使用',
                          primary: true,
                          onTap: busy ? null : () => _applySkin(skin),
                        ),
                      if (owned)
                        _actionButton(
                          label: skin.isPublic ? '设为私密' : '公开',
                          primary: false,
                          onTap: busy ? null : () => _toggleVisibility(skin),
                        ),
                      if (skin.shareToken.isNotEmpty)
                        _actionButton(
                          label: '复制分享链接',
                          primary: false,
                          onTap: () => _copyShareLink(skin),
                        ),
                      if (owned)
                        _actionButton(
                          label: '删除',
                          primary: false,
                          danger: true,
                          onTap: busy ? null : () => _deleteSkin(skin),
                        )
                      else
                        _actionButton(
                          label: '移除',
                          primary: false,
                          danger: true,
                          onTap: busy ? null : () => _removeSkin(skin),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required bool primary,
    required VoidCallback? onTap,
    bool danger = false,
  }) {
    final color = danger
        ? AppColors.error
        : (primary ? context.accentColor : context.textSecondaryColor);
    return SizedBox(
      height: 32,
      child: primary
          ? ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.accentColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(label, style: const TextStyle(fontSize: 12)),
            )
          : OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: color.withOpacity(0.4)),
              ),
              child: Text(label, style: const TextStyle(fontSize: 12)),
            ),
    );
  }
}
