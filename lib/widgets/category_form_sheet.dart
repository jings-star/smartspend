import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';

import '../services/category_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'form_parts.dart';
import 'outline_action_button.dart';
import 'primary_button.dart';

typedef CategoryFormResult = ({String name, String emoji});

const _defaultEmoji = '🏷️';

/// Opens the add / edit category sheet.
/// Returns the chosen name and emoji, or null if the user cancels.
///
/// [isDuplicate] is asked whether a name is already taken (so the form can
/// show the error under the field instead of in a snackbar).
///
/// Looks the same as the recurring transaction sheet (same header, labels,
/// field style and pinned buttons); only the content is different.
Future<CategoryFormResult?> showCategoryFormSheet(
  BuildContext context, {
  String? initialName,
  String? initialEmoji,
  required bool Function(String name) isDuplicate,
}) {
  return showModalBottomSheet<CategoryFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CategoryForm(
      initialName: initialName,
      initialEmoji: initialEmoji,
      isDuplicate: isDuplicate,
    ),
  );
}

class _CategoryForm extends StatefulWidget {
  final String? initialName;
  final String? initialEmoji;
  final bool Function(String name) isDuplicate;

  const _CategoryForm({
    this.initialName,
    this.initialEmoji,
    required this.isDuplicate,
  });

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  static const _maxLength = 30;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late String _emoji;

  bool get _isEdit => widget.initialName != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _emoji = widget.initialEmoji ?? _defaultEmoji;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      (name: CategoryStore.tidyName(_name.text), emoji: _emoji),
    );
  }

  OutlineInputBorder _border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle + title
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.resolveColor(AppColors.border),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit category' : 'Add category',
                        style: AppTheme.heading(17),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.paper),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppTheme.resolveColor(AppColors.border)),
                        ),
                        child: Icon(Icons.close,
                            size: 16,
                            color: AppTheme.resolveColor(AppColors.text)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),

          // Scrollable form
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Live preview (same box style as the form fields)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.resolveColor(AppColors.paper),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: AppTheme.resolveColor(AppColors.border)),
                      ),
                      child: Row(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 150),
                            child: Container(
                              key: ValueKey(_emoji),
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppTheme.resolveColor(
                                    AppColors.terracottaTint),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(_emoji,
                                  style: const TextStyle(fontSize: 24)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _name,
                              builder: (_, v, __) {
                                final empty = v.text.trim().isEmpty;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      empty
                                          ? 'Category name'
                                          : CategoryStore.tidyName(v.text),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.body(
                                        13,
                                        weight: FontWeight.w800,
                                        color: empty
                                            ? AppTheme.resolveColor(
                                                AppColors.textFaint)
                                            : AppTheme.resolveColor(
                                                AppColors.text),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text('Preview',
                                        style: AppTheme.body(11,
                                            color: AppTheme.resolveColor(
                                                AppColors.textMuted))),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Name
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Expanded(child: FormLabel('NAME')),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _name,
                            builder: (_, v, __) => Text(
                              '${v.text.length}/$_maxLength',
                              style: AppTheme.body(10.5,
                                  color:
                                      AppTheme.resolveColor(AppColors.textFaint)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextFormField(
                      controller: _name,
                      maxLength: _maxLength,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _save(),
                      cursorColor: AppTheme.resolveColor(AppColors.terracotta),
                      style: AppTheme.body(13),
                      validator: (v) {
                        final value = (v ?? '').trim();
                        if (value.isEmpty) {
                          return 'Give your category a name';
                        }
                        if (widget.isDuplicate(value)) {
                          return 'This category already exists';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. Groceries',
                        hintStyle: AppTheme.body(13,
                            color: AppTheme.resolveColor(AppColors.textFaint)),
                        counterText: '',
                        filled: true,
                        fillColor: AppTheme.resolveColor(AppColors.paper),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 15),
                        prefixIcon: Icon(Icons.sell_outlined,
                            size: 18,
                            color:
                                AppTheme.resolveColor(AppColors.terracottaDark)),
                        border: _border(AppTheme.resolveColor(AppColors.border)),
                        enabledBorder:
                            _border(AppTheme.resolveColor(AppColors.border)),
                        focusedBorder: _border(
                            AppTheme.resolveColor(AppColors.terracotta)),
                        errorBorder:
                            _border(AppTheme.resolveColor(AppColors.coral)),
                        focusedErrorBorder:
                            _border(AppTheme.resolveColor(AppColors.coral)),
                        errorStyle: AppTheme.body(11,
                            color: AppTheme.resolveColor(AppColors.coral)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Emoji picker (in a bordered box like the other fields)
                    const FormLabel('EMOJI'),
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.resolveColor(AppColors.paper),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: AppTheme.resolveColor(AppColors.border)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: EmojiPicker(
                          onEmojiSelected: (category, emoji) =>
                              setState(() => _emoji = emoji.emoji),
                          config: Config(
                            height: 300,
                            checkPlatformCompatibility: true,
                            emojiViewConfig: EmojiViewConfig(
                              columns: 7,
                              emojiSizeMax: 26,
                              backgroundColor:
                                  AppTheme.resolveColor(AppColors.paper),
                            ),
                            categoryViewConfig: CategoryViewConfig(
                              backgroundColor:
                                  AppTheme.resolveColor(AppColors.paper),
                              indicatorColor:
                                  AppTheme.resolveColor(AppColors.terracotta),
                              iconColor:
                                  AppTheme.resolveColor(AppColors.textMuted),
                              iconColorSelected:
                                  AppTheme.resolveColor(AppColors.terracotta),
                            ),
                            bottomActionBarConfig:
                                const BottomActionBarConfig(enabled: false),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),

          // Pinned buttons
          Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                PrimaryButton(
                  label: _isEdit ? 'Save changes' : 'Add category',
                  onPressed: _save,
                ),
                const SizedBox(height: 10),
                OutlineActionButton(
                  label: 'Cancel',
                  borderColor: AppTheme.resolveColor(AppColors.border),
                  textColor: AppTheme.resolveColor(AppColors.text),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}