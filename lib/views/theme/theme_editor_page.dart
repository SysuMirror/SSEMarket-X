import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/services/media_cache_service.dart';
import 'package:sse_market_x/core/skins/skin_models.dart';
import 'package:sse_market_x/core/theme/theme_spec.dart';
import 'package:sse_market_x/shared/components/media/cached_image.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';
import 'package:sse_market_x/views/theme/theme_presets.dart';
import 'package:sse_market_x/views/theme/theme_widgets.dart';

/// 新建 / 编辑自定义主题：名称、描述、首页风格、配色、圆角与背景双图。
class ThemeEditorPage extends StatefulWidget {
  final ApiService apiService;
  final UserSkin? existing;

  const ThemeEditorPage({
    super.key,
    required this.apiService,
    this.existing,
  });

  @override
  State<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

class _ThemeEditorPageState extends State<ThemeEditorPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late HomeStyle _style;
  late double _cardRadius;
  late ThemePalette _light;
  late ThemePalette _dark;
  String? _presetId;
  late String _mobileUrl;
  late String _desktopUrl;
  late bool _isPublic;
  bool _uploadingMobile = false;
  bool _uploadingDesktop = false;
  bool _submitting = false;

  bool get _isEdit => widget.existing != null;

  ThemePalettePreset? get _selectedPreset =>
      _presetId == null ? null : presetById(_presetId);

  bool get _hasPrimaryOverride {
    final preset = _selectedPreset;
    if (preset != null) {
      return _light.primary != preset.light.primary ||
          _dark.primary != preset.dark.primary;
    }
    return _light.primary != null || _dark.primary != null;
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final spec = existing?.spec ?? ThemeSpec.defaults;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descController = TextEditingController(text: existing?.description ?? '');
    _style = spec.style;
    _cardRadius = spec.cardRadius;
    _light = spec.light;
    _dark = spec.dark;
    _presetId = findMatchingPreset(_light, _dark)?.id;
    _mobileUrl = existing?.mobileUrl ?? '';
    _desktopUrl = existing?.desktopUrl ?? '';
    _isPublic = existing?.isPublic ?? false;
    _nameController.addListener(_onNameChanged);
  }

  void _onNameChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onNameChanged);
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _selectPreset(ThemePalettePreset preset) {
    setState(() {
      _presetId = preset.id;
      _light = preset.light;
      _dark = preset.dark;
    });
  }

  void _setPrimary(Color color) {
    setState(() {
      _light = _light.copyWith(primary: color);
      _dark = _dark.copyWith(primary: color);
    });
  }

  void _restorePresetPrimary() {
    final preset = _selectedPreset;
    if (preset == null) return;
    setState(() {
      _light = preset.light;
      _dark = preset.dark;
    });
  }

  Future<void> _pickAndUpload({required bool mobile}) async {
    if (_uploadingMobile || _uploadingDesktop) return;
    setState(() {
      if (mobile) {
        _uploadingMobile = true;
      } else {
        _uploadingDesktop = true;
      }
    });
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.isNotEmpty ? file.name : 'skin_image.jpg';
      final url = (await widget.apiService.uploadPhoto(bytes, name) ?? '').trim();
      if (!mounted) return;
      if (url.isEmpty) {
        SnackBarHelper.show(context, '上传失败，请稍后重试');
        return;
      }
      setState(() {
        if (mobile) {
          _mobileUrl = url;
        } else {
          _desktopUrl = url;
        }
      });
    } catch (_) {
      if (mounted) SnackBarHelper.show(context, '上传失败，请稍后重试');
    } finally {
      if (mounted) {
        setState(() {
          if (mobile) {
            _uploadingMobile = false;
          } else {
            _uploadingDesktop = false;
          }
        });
      }
    }
  }

  Future<void> _save() async {
    if (_submitting) return;
    final existing = widget.existing;
    final name = _nameController.text.trim();
    final description = _descController.text.trim();
    if (name.isEmpty || name.length > 30) {
      SnackBarHelper.show(context, '请输入 1-30 个字符的主题名称');
      return;
    }
    if (description.length > 120) {
      SnackBarHelper.show(context, '描述不能超过 120 个字符');
      return;
    }
    if (_mobileUrl.isEmpty) {
      SnackBarHelper.show(context, '请上传手机端背景图');
      return;
    }
    final desktopUrl = _desktopUrl.isNotEmpty ? _desktopUrl : _mobileUrl;
    final spec = ThemeSpec(
      style: _style,
      light: _light,
      dark: _dark,
      cardRadius: _cardRadius.roundToDouble(),
    );
    setState(() => _submitting = true);
    final res = existing == null
        ? await widget.apiService.createUserSkin(
            name: name,
            description: description,
            desktopUrl: desktopUrl,
            mobileUrl: _mobileUrl,
            spec: spec,
          )
        : await widget.apiService.updateUserSkin(
            skinID: existing.skinID,
            name: name,
            description: description,
            desktopUrl: desktopUrl,
            mobileUrl: _mobileUrl,
            spec: spec,
          );
    if (!mounted) return;
    if (!res.ok) {
      setState(() => _submitting = false);
      SnackBarHelper.show(context, res.msg.isNotEmpty ? res.msg : '保存失败');
      return;
    }
    final skin = res.skin;
    final skinID = skin?.skinID ?? existing?.skinID;
    final currentPublic = skin?.isPublic ?? existing?.isPublic ?? false;
    var visibilityOk = true;
    var visibilityMsg = '';
    if (skinID != null && _isPublic != currentPublic) {
      final visRes =
          await widget.apiService.setUserSkinVisibility(skinID, _isPublic);
      visibilityOk = visRes.ok;
      visibilityMsg = visRes.msg;
    }
    if (!mounted) return;
    final savedMsg = res.msg.isNotEmpty
        ? res.msg
        : (_isEdit ? '主题已更新' : '主题已创建');
    SnackBarHelper.show(
      context,
      visibilityOk
          ? savedMsg
          : (visibilityMsg.isNotEmpty
              ? visibilityMsg
              : '$savedMsg，但公开状态更新失败'),
    );
    Navigator.of(context).pop(true);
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
          _isEdit ? '编辑主题' : '新建主题',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: context.textPrimaryColor,
          ),
        ),
        centerTitle: false,
        titleSpacing: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _buildPreview(),
          const ThemeSectionTitle(title: '基本信息'),
          ThemeCard(
            child: Column(
              children: [
                TextField(
                  controller: _nameController,
                  maxLength: 30,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    labelText: '主题名称',
                    hintText: '1-30 个字符',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _descController,
                  maxLength: 120,
                  enabled: !_submitting,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: '描述（可选）',
                    hintText: '简单介绍一下这套主题',
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const ThemeSectionTitle(title: '首页风格'),
          ThemeCard(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final style in HomeStyle.values)
                  ChoiceChip(
                    label: Text(style.label, style: const TextStyle(fontSize: 13)),
                    selected: _style == style,
                    onSelected: _submitting
                        ? null
                        : (_) => setState(() => _style = style),
                  ),
              ],
            ),
          ),
          const ThemeSectionTitle(title: '配色方案'),
          ThemeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final preset in themePalettePresets) ...[
                        _PresetChip(
                          preset: preset,
                          selected: _presetId == preset.id,
                          onTap: _submitting ? null : () => _selectPreset(preset),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      '自定义主色',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    const Spacer(),
                    if (_selectedPreset != null && _hasPrimaryOverride)
                      GestureDetector(
                        onTap: _submitting ? null : _restorePresetPrimary,
                        child: Text(
                          '恢复预设主色',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.accentColor,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final color in themePrimarySwatches)
                      _colorSwatch(color),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '只覆盖亮/暗两套的主色，其余配色沿用所选预设。',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.textTertiaryColor,
                  ),
                ),
              ],
            ),
          ),
          const ThemeSectionTitle(title: '卡片圆角'),
          ThemeCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      '圆角大小',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.textSecondaryColor,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_cardRadius.round()}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _cardRadius.clamp(
                    ThemeSpec.minCardRadius,
                    ThemeSpec.maxCardRadius,
                  ),
                  min: ThemeSpec.minCardRadius,
                  max: ThemeSpec.maxCardRadius,
                  divisions: (ThemeSpec.maxCardRadius - ThemeSpec.minCardRadius)
                      .round(),
                  label: '${_cardRadius.round()}',
                  activeColor: context.accentColor,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _cardRadius = v.roundToDouble()),
                ),
              ],
            ),
          ),
          const ThemeSectionTitle(title: '背景图'),
          ThemeCard(
            child: Column(
              children: [
                _uploadRow(
                  label: '手机端背景',
                  status: _mobileUrl.isEmpty ? '未上传（必填）' : '已上传',
                  uploaded: _mobileUrl.isNotEmpty,
                  busy: _uploadingMobile,
                  enabled: !_submitting,
                  onPick: () => _pickAndUpload(mobile: true),
                ),
                _uploadRow(
                  label: '桌面端背景',
                  status: _desktopUrl.isEmpty
                      ? '未上传（留空则复用手机端背景）'
                      : '已上传',
                  uploaded: _desktopUrl.isNotEmpty,
                  busy: _uploadingDesktop,
                  enabled: !_submitting,
                  onPick: () => _pickAndUpload(mobile: false),
                ),
                Divider(height: 20, color: context.dividerColor.withValues(alpha: 0.5)),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '公开到主题仓库',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.textPrimaryColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isPublic ? '其他人可以在主题仓库发现并使用' : '仅自己可见，可通过分享码分享',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.textTertiaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isPublic,
                      onChanged: _submitting
                          ? null
                          : (v) => setState(() => _isPublic = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: _submitting ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.accentColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: context.dividerColor,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _submitting ? '保存中…' : (_isEdit ? '保存修改' : '创建主题'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final name = _nameController.text.trim();
    return ThemeCard(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _mobileUrl.isEmpty
                ? const ThemeImagePlaceholder(
                    width: 54,
                    height: 72,
                    icon: Icons.wallpaper_outlined,
                  )
                : CachedImage(
                    imageUrl: _mobileUrl,
                    width: 54,
                    height: 72,
                    fit: BoxFit.cover,
                    category: CacheCategory.other,
                    errorWidget: const ThemeImagePlaceholder(
                      width: 54,
                      height: 72,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isNotEmpty ? name : '主题预览',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.textPrimaryColor,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    PaletteDots(light: _light, dark: _dark),
                    const SizedBox(width: 8),
                    ThemePill(text: _style.label, color: context.accentColor),
                    const SizedBox(width: 6),
                    Text(
                      '圆角 ${_cardRadius.round()}',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.textTertiaryColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _bgSwatch(_light.background),
                    const SizedBox(width: 4),
                    _bgSwatch(_dark.background),
                    const SizedBox(width: 6),
                    Text(
                      _isPublic ? '公开' : '私密',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.textTertiaryColor,
                      ),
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

  Widget _bgSwatch(Color? color) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color ?? context.backgroundColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: context.dividerColor),
      ),
    );
  }

  Widget _colorSwatch(Color color) {
    final selected = _light.primary == color && _dark.primary == color;
    return GestureDetector(
      onTap: _submitting ? null : () => _setPrimary(color),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? context.textPrimaryColor : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, size: 16, color: Colors.white)
            : null,
      ),
    );
  }

  Widget _uploadRow({
    required String label,
    required String status,
    required bool uploaded,
    required bool busy,
    required bool enabled,
    required VoidCallback onPick,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.textPrimaryColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    color: uploaded
                        ? context.accentColor
                        : context.textTertiaryColor,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 30,
            child: OutlinedButton(
              onPressed: (busy || !enabled) ? null : onPick,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                busy ? '上传中…' : (uploaded ? '更换' : '上传'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final ThemePalettePreset preset;
  final bool selected;
  final VoidCallback? onTap;

  const _PresetChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? context.accentColor.withValues(alpha: 0.1)
                : context.backgroundColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? context.accentColor
                  : context.dividerColor.withValues(alpha: 0.6),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PaletteDots(light: preset.light, dark: preset.dark, size: 11),
              const SizedBox(width: 6),
              Text(
                preset.name,
                style: TextStyle(
                  fontSize: 12,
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
}
