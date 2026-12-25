import 'package:material_ui/material_ui.dart';

import '../../app/config.dart';
import '../../core/design/tokens.dart';

class _Doc extends StatelessWidget {
  const _Doc(this.title, this.sections);
  final String title;
  final List<(String, String)> sections;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title)), body: SelectionArea(child: ListView(padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xxl), children: [
    for (final (h, b) in sections) ...[
      Text(h, style: context.type.titleLarge), const SizedBox(height: Space.xs), Text(b, style: context.type.bodyLarge), const SizedBox(height: Space.xl)],
    if (AppConfig.supportEmail.isNotEmpty) Text('Questions? Write to ${AppConfig.supportEmail}.', style: context.type.bodyMedium),
  ])));
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) => const _Doc('Your privacy', [
    ('On your device', 'Tessera shows, organises and edits the photos and videos you allow it to see. Favourites, albums and edits are kept on this device. None of this is uploaded.'),
    ('When you send', 'The photos you choose are copied to Tessera’s cloud so the person you picked can open them after accepting. Either of you can remove them. An optimised copy has its location and camera details removed; an original keeps them.'),
    ('When you back up', 'Backup is off until you turn it on. It uploads original files, including their location details, to storage that only your account can open in Tessera.'),
    ('What administrators can see', 'The people who run Tessera can see account details such as your username, email, how much storage you use and how often things are shared. The app gives them no way to open your library, your backup or your conversations.\n\nIf someone reports photos you sent them, moderators can view that one share until the report is reviewed.'),
    ('How it’s protected', 'Everything is encrypted on its way to the cloud and while stored there. It isn’t end-to-end encrypted, so the operator of the cloud service could technically access stored files, for example if the law requires it.'),
    ('Deleting', 'You can delete cloud copies, take back anything you sent, or delete your whole account from Profile. Deleting your account erases your backup, shares and conversations.'),
  ]);
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context) => const _Doc('Terms and community rules', [
    ('Your photos are yours', 'You keep every right to them. You allow Tessera to store, resize and deliver them only as needed for the features you use.'),
    ('Share with care', 'Only send photos you have the right to share, and respect the people in them.'),
    ('What isn’t allowed', 'There is no tolerance for abusive or illegal content. Don’t send sexual content involving minors (we report it to the authorities), unwanted nudity, threats, harassment, hate, private images of someone without their consent, spam, or anything illegal. Don’t pretend to be someone else.'),
    ('Reporting and blocking', 'You can report or block anyone from their profile, and report any share. We review reports, may remove content, and may suspend accounts that break these rules.'),
    ('The service', 'Tessera is provided as it is. Keep your own copies of photos that matter to you; backup space is limited.'),
  ]);
}
