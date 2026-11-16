import '../app_palette.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_localizations.dart';
import '../qoout_support_service.dart';

class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _titleController = TextEditingController();
  final _detailsController = TextEditingController();
  final _picker = ImagePicker();

  XFile? _screenshot;
  bool _sending = false;

  @override
  void dispose() {
    _titleController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    try {
      // Keep the original format and bytes; recompressing here can turn
      // PNG screenshots into JPEG or strip alpha/metadata unexpectedly.
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
      );
      if (!mounted || image == null) return;

      final file = File(image.path);
      if (!await file.exists()) {
        _showMessage(
          tr('تعذر قراءة الصورة المختارة.', 'Could not read the selected image.'),
        );
        return;
      }

      final bytes = await file.length();
      if (bytes > QooutSupportService.maxImageBytes) {
        _showMessage(
          tr(
            'حجم الصورة كبير. اختر صورة لا تتجاوز 4 ميجابايت.',
            'The image is too large. Choose an image no larger than 4 MB.',
          ),
        );
        return;
      }

      setState(() => _screenshot = image);
    } catch (error) {
      _showMessage(
        tr('تعذر اختيار الصورة: $error', 'Could not select image: $error'),
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _sendReport() async {
    final title = _titleController.text.trim();
    final details = _detailsController.text.trim();

    if (title.isEmpty || details.length < 10) {
      _showMessage(
        tr(
          'اكتب عنوانًا مختصرًا ووصفًا واضحًا للمشكلة (10 أحرف على الأقل).',
          'Enter a short title and a clear description (at least 10 characters).',
        ),
      );
      return;
    }

    setState(() => _sending = true);

    try {
      final imageBytes = _screenshot == null
          ? null
          : await _screenshot!.readAsBytes();

      await QooutSupportService.sendReport(
        title: title,
        message: details,
        imageBytes: imageBytes,
        imageMimeType: _screenshot?.mimeType,
        imageName: _screenshot?.name,
      );

      if (!mounted) return;
      _titleController.clear();
      _detailsController.clear();
      setState(() => _screenshot = null);
      _showMessage(
        tr(
          'تم إرسال البلاغ بنجاح إلى فريق قُوت. شكرًا لمساعدتنا!',
          'Your report was sent successfully to Qoout Support. Thank you!',
        ),
      );
    } on QooutSupportException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage(
        tr(
          'تعذر إرسال البلاغ: $error',
          'Could not send the report: $error',
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('الإبلاغ عن مشكلة', 'Report a problem')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [appPalette.tone(Color(0xFF3E5646)), appPalette.tone(Color(0xFF166A46))],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(
                    Icons.bug_report_outlined,
                    color: Color(0xFFE4D2A9),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('ساعدنا نحسّن قُوت', 'Help us improve Qoout'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        tr(
                          'اكتب المشكلة، ويمكنك إرفاق صورة للشاشة لتوضيحها.',
                          'Describe the issue and attach a screenshot if it helps.',
                        ),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .88),
                          height: 1.5,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _fieldCard(
            colors: colors,
            child: TextField(
              controller: _titleController,
              textInputAction: TextInputAction.next,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: tr('عنوان المشكلة', 'Issue title'),
                hintText: tr(
                  'مثال: تعذر تحديث مواقيت الصلاة',
                  'Example: Prayer times do not refresh',
                ),
                border: InputBorder.none,
                counterText: '',
              ),
            ),
          ),
          const SizedBox(height: 11),
          _fieldCard(
            colors: colors,
            child: TextField(
              controller: _detailsController,
              minLines: 5,
              maxLines: 9,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tr('تفاصيل المشكلة', 'Issue details'),
                hintText: tr(
                  'ما الذي حدث؟ وما الخطوات التي أدت إلى المشكلة؟',
                  'What happened, and what steps led to the issue?',
                ),
                alignLabelWithHint: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: Theme.of(context).dividerColor.withValues(alpha: .4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.image_outlined, color: appPalette.icon),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('صورة توضيحية (اختياري)', 'Screenshot (optional)'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _sending ? null : _pickScreenshot,
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 18,
                      ),
                      label: Text(tr('اختيار صورة', 'Choose image')),
                    ),
                  ],
                ),
                if (_screenshot != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(_screenshot!.path),
                      width: double.infinity,
                      height: 190,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => SizedBox(
                        height: 80,
                        child: Center(
                          child: Text(
                            tr(
                              'تعذر عرض الصورة المختارة.',
                              'Could not preview the selected image.',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: _sending
                          ? null
                          : () => setState(() => _screenshot = null),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: Text(tr('إزالة الصورة', 'Remove image')),
                    ),
                  ),
                ] else
                  Text(
                    tr(
                      'يمكنك إرفاق صورة واحدة بحد أقصى 4 ميجابايت.',
                      'You can attach one image up to 4 MB.',
                    ),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            tr('يُرفق مع البلاغ موديل الهاتف والشركة المصنّعة وإصدار النظام للمساعدة في تشخيص المشكلة.',
                'Your report includes the phone model, manufacturer and system version to help diagnose the issue.'),
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.6),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sending ? null : _sendReport,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(
              _sending
                  ? tr('جارٍ إرسال البلاغ...', 'Sending report…')
                  : tr('إرسال البلاغ', 'Send report'),
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldCard({required ColorScheme colors, required Widget child}) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(13, 7, 13, 2),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: .4),
        ),
      ),
      child: child,
    );
  }
}
