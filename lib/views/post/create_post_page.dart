import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sse_market_x/core/api/api_service.dart';
import 'package:sse_market_x/core/models/user_model.dart';
import 'package:sse_market_x/core/models/music_model.dart';
import 'package:sse_market_x/core/models/staff_alias_model.dart';
import 'package:sse_market_x/core/models/lottery_model.dart';
import 'package:sse_market_x/core/services/storage_service.dart';
import 'package:sse_market_x/views/post/markdown_help_page.dart';
import 'package:sse_market_x/shared/components/cards/post_preview_card.dart';
import 'package:sse_market_x/shared/components/markdown/latex_markdown.dart';
import 'package:sse_market_x/shared/components/media/image_editor.dart';
import 'package:sse_market_x/shared/components/utils/snackbar_helper.dart';
import 'package:sse_market_x/shared/components/inputs/toolbar_icon_button.dart';
import 'package:sse_market_x/shared/components/inputs/emoji_picker.dart';
import 'package:sse_market_x/shared/components/overlays/custom_dialog.dart';
import 'package:sse_market_x/shared/components/inputs/custom_dropdown.dart';
import 'package:sse_market_x/shared/theme/app_colors.dart';

/// 创建帖子页面
class CreatePostPage extends StatefulWidget {
  final ApiService apiService;
  final bool isEmbedded;
  final bool isActive;
  final Function(String title, String content)? onPreviewUpdate;
  final VoidCallback? onPostSuccess;

  /// 是否从打分页面进入，用于默认选中“打分”分区并跳过草稿加载
  final bool fromRatingPage;

  const CreatePostPage({
    super.key,
    required this.apiService,
    this.isEmbedded = false,
    this.isActive = true,
    this.onPreviewUpdate,
    this.onPostSuccess,
    this.fromRatingPage = false,
  });

  @override
  State<CreatePostPage> createState() => _CreatePostPageState();
}

class _CreatePostPageState extends State<CreatePostPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  bool _isSubmitting = false;
  bool _showPreview = false;
  bool _isUploading = false;
  String _selectedPartition = '主页';
  Timer? _debounce;
  bool _draftLoaded = false;

  // 发帖选项（对齐 web PostView）
  bool _isPrivate = false;
  bool _postPinned = false;

  // 抽奖帖配置
  String _postKind = 'normal'; // normal | lottery
  String _lotteryMode = 'random'; // random | wish
  DateTime? _lotteryDrawAt;
  final List<_LotteryPrizeDraft> _lotteryPrizes = <_LotteryPrizeDraft>[
    _LotteryPrizeDraft(),
  ];

  // 打分帖子：新版 /auth/rating/post/create 需要 categoryID
  List<Map<String, dynamic>> _ratingCategories = [];
  int? _selectedCategoryID;
  bool _loadingCategories = false;

  final ImagePicker _imagePicker = ImagePicker();

  UserModel _user = UserModel.empty();
  List<StaffAliasModel> _staffAliases = const <StaffAliasModel>[];

  /// 显示名称分区列表
  final List<String> _displayPartitions = [
    '主页',
    '学习交流',
    '生活日常',
    '社团活动',
    '实习就业',
    '期末资料',
    '宿舍生活',
    '技术分享',
    '课程专区',
    '组团捞人',
    '其他',
  ];

  /// 显示名称 -> API 名称（当前 content partitions 与 API 同名）
  final Map<String, String> _displayToApiPartition = {
    '主页': '主页',
    '学习交流': '学习交流',
    '生活日常': '生活日常',
    '社团活动': '社团活动',
    '实习就业': '实习就业',
    '期末资料': '期末资料',
    '宿舍生活': '宿舍生活',
    '技术分享': '技术分享',
    '课程专区': '课程专区',
    '组团捞人': '组团捞人',
    '其他': '其他',
  };

  @override
  void initState() {
    super.initState();
    _loadUser();
    _loadStaffAliases();

    _titleController.addListener(_onTextChanged);
    _contentController.addListener(_onTextChanged);

    // 如果从打分页面进入：默认选中“打分”，且不加载草稿
    if (widget.fromRatingPage) {
      _selectedPartition = '打分';
      _draftLoaded = true; // 标记为已处理，避免后续 didUpdateWidget 再次加载
      _loadRatingCategories();
    } else {
      // 仅在普通入口且已激活时加载草稿
      if (widget.isActive) {
        _loadDraft();
        _draftLoaded = true;
        // Initial preview update
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updatePreview();
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant CreatePostPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Load draft when becoming active for the first time
    if (!widget.fromRatingPage) {
      if (widget.isActive && !oldWidget.isActive && !_draftLoaded) {
        _loadDraft();
        _draftLoaded = true;
        // Trigger initial preview
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updatePreview();
        });
      }
    }
  }

  @override
  void dispose() {
    _titleController.removeListener(_onTextChanged);
    _contentController.removeListener(_onTextChanged);
    _titleController.dispose();
    _contentController.dispose();
    for (final p in _lotteryPrizes) {
      p.dispose();
    }
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadUser() async {
    // 优先使用缓存的用户信息（立即可用）
    final cachedUser = StorageService().user;
    if (cachedUser != null && mounted) {
      setState(() {
        _user = cachedUser;
      });
    }

    // 然后从 API 获取最新信息（包括详细的 score）
    try {
      final basic = await widget.apiService.getUserInfo();
      UserModel detailed = basic;
      // 获取详细信息（包含 score 和 intro）
      if (basic.phone.isNotEmpty) {
        final d = await widget.apiService.getDetailedUserInfo(basic.phone);
        detailed = basic.copyWith(score: d.score, intro: d.intro, customTitle: d.customTitle);
      }
      if (mounted) {
        setState(() {
          _user = detailed;
        });
      }
    } catch (e) {
      debugPrint('获取用户信息失败: $e');
    }
  }

  void _insertMarkdown(String prefix, String suffix, {String? placeholder}) {
    final text = _contentController.text;
    final selection = _contentController.selection;

    if (selection.start < 0) {
      final insertText = placeholder ?? '';
      final newText = text + prefix + insertText + suffix;
      _contentController.text = newText;
      if (placeholder != null) {
        // 选中示例文字
        _contentController.selection = TextSelection(
          baseOffset: text.length + prefix.length,
          extentOffset: text.length + prefix.length + insertText.length,
        );
      } else {
        _contentController.selection =
            TextSelection.collapsed(offset: newText.length - suffix.length);
      }
      return;
    }

    final start = selection.start;
    final end = selection.end;

    final selectedText = text.substring(start, end);
    final insertText =
        selectedText.isNotEmpty ? selectedText : (placeholder ?? '');
    final newText = text.substring(0, start) +
        prefix +
        insertText +
        suffix +
        text.substring(end);

    _contentController.text = newText;
    if (insertText.isNotEmpty) {
      _contentController.selection = TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + insertText.length,
      );
    } else {
      _contentController.selection =
          TextSelection.collapsed(offset: start + prefix.length);
    }
    _onTextChanged();
  }

  Future<void> _loadStaffAliases() async {
    final aliases = await widget.apiService.getStaffAliases();
    if (mounted && aliases.isNotEmpty) {
      setState(() => _staffAliases = aliases);
    }
  }

  /// 在光标处插入原始文本（表情、@、音乐标记等）。
  void _insertRaw(String insert) {
    final text = _contentController.text;
    final selection = _contentController.selection;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;
    final newText = text.substring(0, start) + insert + text.substring(end);
    _contentController.text = newText;
    _contentController.selection =
        TextSelection.collapsed(offset: start + insert.length);
    _onTextChanged();
  }

  Future<void> _showStaffPicker() async {
    final alias = await showModalBottomSheet<StaffAliasModel>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('要 @ 哪位开发人员？',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            for (final item in _staffAliases)
              ListTile(
                leading: const CircleAvatar(
                  radius: 18,
                  child: Icon(Icons.alternate_email, size: 18),
                ),
                title: Text(item.title.isNotEmpty ? item.title : item.alias),
                subtitle: Text('@${item.alias}'),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (alias != null) _insertRaw('@${alias.alias} ');
  }

  Future<void> _showEmojiPicker() async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: EmojiPicker(
          onEmojiSelected: (e) => Navigator.pop(context, e),
          onClose: () => Navigator.pop(context),
        ),
      ),
    );
    if (emoji != null && emoji.isNotEmpty) _insertRaw(emoji);
  }

  Future<void> _showMusicPicker() async {
    final music = await showModalBottomSheet<MusicModel>(
      context: context,
      showDragHandle: true,
      builder: (context) => _MusicPickerSheet(apiService: widget.apiService),
    );
    if (music != null) {
      _insertRaw('\n::music ${music.musicID}::\n');
    }
  }

  Future<void> _loadRatingCategories() async {
    setState(() => _loadingCategories = true);
    final categories = await widget.apiService.getRatingCategories();
    if (!mounted) return;
    setState(() {
      _ratingCategories = categories;
      _loadingCategories = false;
      if (_ratingCategories.isNotEmpty) {
        _selectedCategoryID ??= int.tryParse(
          (_ratingCategories.first['categoryID'] ??
                  _ratingCategories.first['CategoryID'] ??
                  '')
              .toString(),
        );
      }
    });
  }

  Future<void> _onSubmit() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    // 验证输入
    if (title.isEmpty) {
      _showMessage('请输入标题');
      return;
    }

    if (title.length > 100) {
      _showMessage('标题不能超过100个字符');
      return;
    }

    if (content.isEmpty) {
      _showMessage('请输入内容');
      return;
    }

    if (content.length > 5000) {
      _showMessage('内容不能超过5000个字符');
      return;
    }

    if (_user.phone.isEmpty) {
      _showMessage('用户信息获取失败，请重新登录');
      return;
    }

    if (widget.fromRatingPage && _selectedCategoryID == null) {
      _showMessage('请选择打分分类');
      return;
    }

    final apiPartition = _displayToApiPartition[_selectedPartition] ?? '主页';
    final isLottery = !widget.fromRatingPage && _postKind == 'lottery';
    if (isLottery) {
      final err = _validateLotteryConfig();
      if (err != null) {
        _showMessage(err);
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      bool success;
      if (widget.fromRatingPage) {
        final ratingPostID = await widget.apiService.createRatingPost(
          categoryID: _selectedCategoryID!,
          title: title,
          content: content,
        );
        success = ratingPostID != null;
      } else if (isLottery) {
        final drawAt = _formatDrawAt(_lotteryDrawAt!);
        final prizes = _lotteryPrizes
            .map((p) => LotteryPrizeInput(
                  name: p.name.text.trim(),
                  quantity: p.quantity,
                  wishKeyword: _lotteryMode == 'wish'
                      ? p.keyword.text.trim()
                      : '',
                ))
            .toList();
        final res = await widget.apiService.createLotteryPost(
          title: title,
          content: content,
          partition: apiPartition,
          userTelephone: _user.phone,
          mode: _lotteryMode,
          drawAt: drawAt,
          prizes: prizes,
          isPrivate: _isPrivate,
        );
        success = res.ok;
        _showMessage(res.msg);
      } else {
        success = await widget.apiService.createPost(
          title,
          content,
          apiPartition,
          _user.phone,
          isPrivate: _isPrivate,
          pinned: _postPinned,
        );
      }

      if (success && mounted) {
        if (!isLottery) _showMessage('发布成功');
        _clearDraft();

        if (widget.isEmbedded) {
          if (widget.onPostSuccess != null) {
            widget.onPostSuccess!();
          }
          // Reset form
          _titleController.clear();
          _contentController.clear();
          setState(() {
            _selectedPartition = '主页';
            _isPrivate = false;
            _postPinned = false;
            _postKind = 'normal';
          });
        } else {
          Navigator.of(context).pop(true);
        }
      } else if (mounted && !isLottery) {
        _showMessage('发布失败，请重试');
      }
    } catch (e) {
      debugPrint('发布失败: $e');
      if (mounted) {
        _showMessage('发布失败，请检查网络连接');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    SnackBarHelper.show(context, message);
  }

  void _onTextChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _saveDraft();
      _updatePreview();
    });
  }

  void _updatePreview() {
    if (widget.onPreviewUpdate != null) {
      final title = _titleController.text.trim();
      final content = _contentController.text.trim();
      widget.onPreviewUpdate!(title, content);
    }
  }

  Future<void> _pickAndUploadImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
      );

      if (image == null) return;

      final imageBytes = await image.readAsBytes();

      if (!mounted) return;

      // 打开图片编辑器
      final editedBytes = await ImageEditorPage.show(
        context,
        imageBytes: imageBytes,
        enableCrop: true,
        enableAdjust: true,
      );

      if (editedBytes == null || !mounted) return;

      setState(() {
        _isUploading = true;
      });

      final fileName = 'img_${DateTime.now().millisecondsSinceEpoch}.png';
      final imageUrl =
          await widget.apiService.uploadPhoto(editedBytes, fileName);

      if (imageUrl != null && mounted) {
        // URL encode the image URL to handle special characters
        final encodedUrl = Uri.encodeFull(imageUrl);
        // 插入 Markdown 格式的图片链接
        final markdownImage = '![$fileName]($encodedUrl)';
        final currentText = _contentController.text;
        final selection = _contentController.selection;
        final cursorPos = selection.baseOffset >= 0
            ? selection.baseOffset
            : currentText.length;

        final newText = currentText.substring(0, cursorPos) +
            markdownImage +
            currentText.substring(cursorPos);

        _contentController.text = newText;
        // 移动光标到插入内容之后
        _contentController.selection = TextSelection.collapsed(
          offset: cursorPos + markdownImage.length,
        );

        _showMessage('图片上传成功');
      } else if (mounted) {
        _showMessage('图片上传失败');
      }
    } catch (e) {
      debugPrint('选择或上传图片失败: $e');
      if (mounted) {
        _showMessage('图片上传失败');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('draft_title', _titleController.text);
    await prefs.setString('draft_content', _contentController.text);
    await prefs.setString('draft_partition', _selectedPartition);
  }

  Future<void> _clearDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('draft_title');
    await prefs.remove('draft_content');
    await prefs.remove('draft_partition');
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final title = prefs.getString('draft_title');
    final content = prefs.getString('draft_content');
    final partition = prefs.getString('draft_partition');

    if (title != null || content != null || partition != null) {
      final load = await showCustomDialog(
        context: context,
        title: '加载草稿',
        content: '检测到有未提交的草稿，是否加载？',
        cancelText: '新建',
        confirmText: '加载',
      );

      if (load == true && mounted) {
        setState(() {
          _titleController.text = title ?? '';
          _contentController.text = content ?? '';
          _selectedPartition = partition ?? '主页';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.backgroundColor,
      appBar: widget.isEmbedded
          ? null
          : AppBar(
              backgroundColor: context.surfaceColor,
              elevation: 0,
              leading: IconButton(
                icon: Icon(Icons.arrow_back, color: context.textPrimaryColor),
                onPressed: () => Navigator.of(context).pop(),
              ),
              title: Text(
                _showPreview ? '预览' : '新建帖子',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.textPrimaryColor,
                ),
              ),
              centerTitle: false,
              titleSpacing: 0,
              actions: [
                // Markdown 帮助
                IconButton(
                  icon: Icon(Icons.help_outline,
                      color: context.textSecondaryColor),
                  tooltip: 'Markdown帮助',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MarkdownHelpPage(),
                      ),
                    );
                  },
                ),
                // 预览按钮
                if (widget.onPreviewUpdate == null)
                  IconButton(
                    icon: Icon(
                      _showPreview ? Icons.edit : Icons.visibility,
                      color: _showPreview
                          ? context.accentColor
                          : context.textSecondaryColor,
                    ),
                    tooltip: _showPreview ? '编辑' : '预览',
                    onPressed: () {
                      setState(() {
                        _showPreview = !_showPreview;
                      });
                    },
                  ),
                TextButton(
                  onPressed: _isSubmitting ? null : _onSubmit,
                  child: Text(
                    '提交',
                    style: TextStyle(
                      fontSize: 16,
                      color: _isSubmitting
                          ? context.textSecondaryColor
                          : context.accentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
      body: Column(
        children: [
          // Custom header for embedded mode
          if (widget.isEmbedded)
            Container(
              color: context.surfaceColor,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '新建',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: context.textPrimaryColor,
                      ),
                    ),
                  ),
                  // Markdown 帮助
                  IconButton(
                    icon: Icon(Icons.help_outline,
                        color: context.textSecondaryColor),
                    tooltip: 'Markdown帮助',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const MarkdownHelpPage(),
                        ),
                      );
                    },
                  ),
                  // 预览按钮
                  if (widget.onPreviewUpdate == null)
                    IconButton(
                      icon: Icon(
                        _showPreview ? Icons.edit : Icons.visibility,
                        color: _showPreview
                            ? context.accentColor
                            : context.textSecondaryColor,
                      ),
                      tooltip: _showPreview ? '编辑' : '预览',
                      onPressed: () {
                        setState(() {
                          _showPreview = !_showPreview;
                        });
                      },
                    ),
                  TextButton(
                    onPressed: _isSubmitting ? null : _onSubmit,
                    child: Text(
                      '提交',
                      style: TextStyle(
                        fontSize: 16,
                        color: _isSubmitting
                            ? context.textSecondaryColor
                            : context.accentColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          // Main content - 邮件编写风格
          Expanded(
            child: SingleChildScrollView(
              child: _buildUnifiedComposer(),
            ),
          ),
        ],
      ),
    );
  }

  /// 统一的编写器（邮件风格）
  Widget _buildUnifiedComposer() {
    // 预览模式：显示类似帖子详情的预览效果
    if (_showPreview) {
      return _buildFullPreview();
    }

    // 编辑模式：显示输入表单
    return Container(
      color: context.surfaceColor,
      child: Column(
        children: [
          // 标题输入
          _buildTitleInput(),
          // 虚线分隔线
          _buildDashedDivider(),
          // 分区 / 打分分类选择
          if (widget.fromRatingPage)
            _buildCategorySelector()
          else ...[
            _buildPartitionSelector(),
            _buildPostOptions(),
            if (_postKind == 'lottery') _buildLotteryPanel(),
          ],
          // 虚线分隔线
          _buildDashedDivider(),
          // 内容输入区
          _buildContentInput(),
        ],
      ),
    );
  }

  /// 虚线分隔线
  Widget _buildDashedDivider() {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          return CustomPaint(
            size: Size(constraints.maxWidth, 1),
            painter: DashedLinePainter(color: context.dividerColor),
          );
        },
      ),
    );
  }

  /// 标题输入
  Widget _buildTitleInput() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '标题',
              style: TextStyle(
                fontSize: 15,
                color: context.textSecondaryColor,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: _titleController,
              decoration: InputDecoration(
                hintText: '请输入标题',
                hintStyle: TextStyle(
                  color: context.textTertiaryColor,
                  fontSize: 15,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                isDense: true,
              ),
              style: TextStyle(
                fontSize: 16,
                color: context.textPrimaryColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 打分分类选择器（新版打分接口需要 categoryID）
  Widget _buildCategorySelector() {
    final ids = _ratingCategories
        .map((c) => int.tryParse(
              (c['categoryID'] ?? c['CategoryID'] ?? '').toString(),
            ))
        .whereType<int>()
        .toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '分类',
              style: TextStyle(
                fontSize: 15,
                color: context.textSecondaryColor,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: _loadingCategories
                  ? const Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : ids.isEmpty
                      ? Text(
                          '暂无打分分类',
                          style: TextStyle(
                            fontSize: 14,
                            color: context.textTertiaryColor,
                          ),
                        )
                      : CustomDropdown<int>(
                          value: _selectedCategoryID ?? ids.first,
                          items: ids,
                          itemBuilder: (id) {
                            final cat = _ratingCategories.firstWhere(
                              (c) =>
                                  (c['categoryID'] ?? c['CategoryID'])
                                      .toString() ==
                                  id.toString(),
                              orElse: () => <String, dynamic>{},
                            );
                            return (cat['name'] ?? cat['Name'] ?? id)
                                .toString();
                          },
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedCategoryID = value);
                              _onTextChanged();
                            }
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }

  /// 分区选择器
  Widget _buildPartitionSelector() {
    return Padding(
      padding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 2), // 与标题区域一致
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12), // 与标题区域保持一致
            child: Text(
              '分区',
              style: TextStyle(
                fontSize: 15,
                color: context.textSecondaryColor,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: CustomDropdown<String>(
                value: _selectedPartition,
                items: _displayPartitions,
                itemBuilder: (partition) => partition,
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _selectedPartition = value;
                    });
                    _onTextChanged();
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _validateLotteryConfig() {
    if (_lotteryDrawAt == null) return '请设置开奖时间';
    if (!_lotteryDrawAt!.isAfter(DateTime.now())) return '开奖时间须晚于当前时间';
    for (final p in _lotteryPrizes) {
      if (p.name.text.trim().isEmpty) return '请填写奖品名称';
      if (p.quantity < 1) return '奖品数量须大于 0';
      if (_lotteryMode == 'wish' && p.keyword.text.trim().isEmpty) {
        return '许愿模式须为每个奖品设置关键词';
      }
    }
    return null;
  }

  String _formatDrawAt(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  Future<void> _pickLotteryDrawAt() async {
    final now = DateTime.now();
    final initial = _lotteryDrawAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _lotteryDrawAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute, 0);
    });
  }

  Widget _optionChip(
    String label, {
    IconData? icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? context.accentColor.withOpacity(0.1)
              : context.backgroundColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? context.accentColor
                : context.dividerColor.withOpacity(0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected
                    ? context.accentColor
                    : context.textSecondaryColor,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color:
                    selected ? context.accentColor : context.textSecondaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 发帖选项：普通帖/抽奖帖、仅自己可见、置顶 1 小时（对齐 web PostView）。
  Widget _buildPostOptions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _optionChip(
                '普通帖',
                selected: _postKind == 'normal',
                onTap: () => setState(() => _postKind = 'normal'),
              ),
              _optionChip(
                '抽奖帖',
                icon: Icons.card_giftcard,
                selected: _postKind == 'lottery',
                onTap: () => setState(() => _postKind = 'lottery'),
              ),
              _optionChip(
                _isPrivate ? '仅自己可见' : '私密',
                icon: Icons.lock_outline,
                selected: _isPrivate,
                onTap: () => setState(() => _isPrivate = !_isPrivate),
              ),
              if (_selectedPartition == '主页')
                _optionChip(
                  _postPinned ? '已选置顶 1 小时' : '置顶 1 小时',
                  icon: Icons.push_pin_outlined,
                  selected: _postPinned,
                  onTap: () => setState(() => _postPinned = !_postPinned),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 抽奖配置面板（对齐 web `LotteryConfigPanel.vue`）。
  Widget _buildLotteryPanel() {
    final drawLabel =
        _lotteryDrawAt == null ? '选择开奖时间' : _formatDrawAt(_lotteryDrawAt!);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.dividerColor.withOpacity(0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.card_giftcard, size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                '抽奖设置',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickLotteryDrawAt,
                  icon: const Icon(Icons.calendar_today_outlined, size: 14),
                  label: Text(
                    drawLabel,
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: const Size(0, 34),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('随机', style: TextStyle(fontSize: 12)),
                selected: _lotteryMode == 'random',
                onSelected: (_) => setState(() => _lotteryMode = 'random'),
              ),
              ChoiceChip(
                label: const Text('许愿', style: TextStyle(fontSize: 12)),
                selected: _lotteryMode == 'wish',
                onSelected: (_) => setState(() => _lotteryMode = 'wish'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _lotteryMode == 'wish'
                ? '评论包含奖品关键词即进入该奖池，每人每池一次，到期自动开奖'
                : '开奖时从所有评论者中随机抽取中奖者',
            style: TextStyle(fontSize: 11, color: context.textTertiaryColor),
          ),
          const SizedBox(height: 10),
          Text(
            '奖品（${_lotteryPrizes.length}）',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.textSecondaryColor,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _lotteryPrizes.length; i++) _buildPrizeRow(i),
          const SizedBox(height: 2),
          TextButton.icon(
            onPressed: () =>
                setState(() => _lotteryPrizes.add(_LotteryPrizeDraft())),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('添加奖品', style: TextStyle(fontSize: 12)),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrizeRow(int index) {
    final prize = _lotteryPrizes[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 16,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                      fontSize: 12, color: context.textSecondaryColor),
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: TextField(
                    controller: prize.name,
                    maxLength: 20,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: '奖品名称',
                      counterText: '',
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: prize.quantity > 1
                    ? () => setState(() => prize.quantity--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline, size: 18),
              ),
              Text(
                '${prize.quantity}',
                style: TextStyle(
                    fontSize: 12, color: context.textPrimaryColor),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => setState(
                    () => prize.quantity = (prize.quantity + 1).clamp(1, 99)),
                icon: const Icon(Icons.add_circle_outline, size: 18),
              ),
              if (_lotteryPrizes.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () => setState(() {
                    _lotteryPrizes.removeAt(index).dispose();
                  }),
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppColors.error),
                ),
            ],
          ),
          if (_lotteryMode == 'wish')
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 4),
              child: SizedBox(
                height: 34,
                child: TextField(
                  controller: prize.keyword,
                  maxLength: 12,
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    hintText: '许愿关键词',
                    counterText: '',
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 内容输入区
  Widget _buildContentInput() {
    return Column(
      children: [
        // 工具栏
        _buildToolbar(),
        // 内容输入/预览
        if (_showPreview) _buildPreview() else _buildEditor(),
      ],
    );
  }

  /// 工具栏
  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 左侧：Markdown 格式按钮
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_showPreview) ...[
                ToolbarIconButton(
                  icon: Icons.title,
                  tooltip: '标题：## 二级标题',
                  onPressed: () =>
                      _insertMarkdown('\n## ', '\n', placeholder: '二级标题'),
                ),
                ToolbarIconButton(
                  icon: Icons.format_bold,
                  tooltip: '粗体：**粗体文字**',
                  onPressed: () =>
                      _insertMarkdown('**', '**', placeholder: '粗体文字'),
                ),
                ToolbarIconButton(
                  icon: Icons.format_italic,
                  tooltip: '斜体：*斜体文字*',
                  onPressed: () =>
                      _insertMarkdown('*', '*', placeholder: '斜体文字'),
                ),
                ToolbarIconButton(
                  icon: Icons.format_list_bulleted,
                  tooltip: '无序列表：- 列表项',
                  onPressed: () =>
                      _insertMarkdown('\n- ', '\n', placeholder: '列表项'),
                ),
                ToolbarIconButton(
                  icon: Icons.code,
                  tooltip: '代码：`代码`',
                  onPressed: () => _insertMarkdown('`', '`', placeholder: '代码'),
                ),
                ToolbarIconButton(
                  icon: Icons.format_quote,
                  tooltip: '引用：> 引用内容',
                  onPressed: () =>
                      _insertMarkdown('\n> ', '\n', placeholder: '引用内容'),
                ),
              ],
            ],
          ),
          // 右侧：表情 / 音乐 / 图片 / @职位（与 web 编辑器对齐）
          if (!_showPreview)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToolbarIconButton(
                  icon: Icons.emoji_emotions_outlined,
                  tooltip: '插入表情',
                  onPressed: _showEmojiPicker,
                ),
                ToolbarIconButton(
                  icon: Icons.queue_music,
                  tooltip: '插入音乐',
                  onPressed: _showMusicPicker,
                ),
                if (_staffAliases.isNotEmpty)
                  ToolbarIconButton(
                    icon: Icons.alternate_email,
                    tooltip: '@ 开发人员',
                    onPressed: _showStaffPicker,
                  ),
                ToolbarIconButton(
                  icon: _isUploading ? Icons.hourglass_empty : Icons.image,
                  tooltip: '上传图片',
                  onPressed: _isUploading ? null : _pickAndUploadImage,
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// 编辑器
  Widget _buildEditor() {
    return TextField(
      controller: _contentController,
      maxLines: null,
      minLines: 20, // 增加初始高度
      decoration: InputDecoration(
        hintText: '请输入内容，支持 Markdown 格式...',
        hintStyle: TextStyle(
          color: context.textSecondaryColor,
          fontSize: 15,
        ),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      ),
      style: TextStyle(
        fontSize: 15,
        color: context.textPrimaryColor,
        height: 1.5,
      ),
    );
  }

  /// 预览（仅内容部分，用于内容输入区）
  Widget _buildPreview() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 400),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: _contentController.text.trim().isEmpty
          ? Center(
              child: Text(
                '暂无内容预览',
                style: TextStyle(
                  fontSize: 14,
                  color: context.textSecondaryColor,
                ),
              ),
            )
          : LatexMarkdown(
              data: _contentController.text,
            ),
    );
  }

  /// 完整预览（类似帖子详情页的效果）
  Widget _buildFullPreview() {
    return PostPreviewCard(
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      user: _user,
    );
  }
}

/// 发帖页「插入音乐」选歌面板（对齐 web MusicPickerDialog 的“我的音乐”部分）。
class _MusicPickerSheet extends StatefulWidget {
  final ApiService apiService;

  const _MusicPickerSheet({required this.apiService});

  @override
  State<_MusicPickerSheet> createState() => _MusicPickerSheetState();
}

class _MusicPickerSheetState extends State<_MusicPickerSheet> {
  late Future<List<MusicModel>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.apiService.getMusicList(mine: true, limit: 50);
  }

  String _duration(int seconds) {
    if (seconds <= 0) return '';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Text('插入音乐',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: context.textPrimaryColor)),
                  const Spacer(),
                  Text('我上传的音乐',
                      style: TextStyle(
                          fontSize: 12, color: context.textSecondaryColor)),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<MusicModel>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final list = snapshot.data ?? const <MusicModel>[];
                  if (list.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          '还没有上传过音乐\n可先在网页版「音乐」里上传，再回来插入',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.textSecondaryColor),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final music = list[index];
                      return ListTile(
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: context.accentColor.withAlpha(20),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.music_note,
                              color: AppColors.primary),
                        ),
                        title: Text(music.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            if (music.artist.isNotEmpty) music.artist,
                            _duration(music.durationSec),
                          ].where((e) => e.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.add_circle_outline),
                        onTap: () => Navigator.pop(context, music),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 虚线绘制器
class DashedLinePainter extends CustomPainter {
  final Color color;

  DashedLinePainter({this.color = const Color(0xFFE0E0E0)});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;

    const dashWidth = 4.0;
    const dashSpace = 4.0;
    double startX = 0;

    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, 0),
        Offset(startX + dashWidth, 0),
        paint,
      );
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _LotteryPrizeDraft {
  final TextEditingController name = TextEditingController();
  final TextEditingController keyword = TextEditingController();
  int quantity = 1;

  void dispose() {
    name.dispose();
    keyword.dispose();
  }
}
