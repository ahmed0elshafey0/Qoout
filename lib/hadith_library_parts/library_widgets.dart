part of '../hadith_library.dart';

class _ManageBooksBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _ManageBooksBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_darkGreen, _green]),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: _green.withValues(alpha: dark ? .12 : .16), blurRadius: 15, offset: const Offset(0, 6))],
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.library_add_rounded, color: Color(0xFFE4D2A8), size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('تحميل / تعديل الكتب'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(tr('حمّل كتبًا جديدة أو أدِر الكتب الموجودة على جهازك'), style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 12, height: 1.45)),
                  ],
                ),
              ),
              Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  const _LibraryMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: compact ? 28 : 46),
      child: Column(
        children: [
          Icon(icon, size: 45, color: appPalette.icon),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: colors.onSurface)),
          const SizedBox(height: 7),
          Text(message, textAlign: TextAlign.center, style: TextStyle(height: 1.6, color: colors.onSurfaceVariant)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.download_rounded), label: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  final HadithBook book;
  const _BookTile({required this.book});

  @override
  Widget build(BuildContext context) => Card(
        color: Theme.of(context).colorScheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: _green.withValues(alpha: .09), borderRadius: BorderRadius.circular(13)),
            child: Icon(Icons.menu_book_rounded, color: appPalette.icon),
          ),
          title: Text(book.displayTitle, style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
          subtitle: Text(book.displayAuthor, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
          trailing: Icon(isEnglish ? Icons.chevron_right : Icons.chevron_left, color: Theme.of(context).colorScheme.onSurfaceVariant),
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => HadithChaptersPage(book: book))),
        ),
      );
}
