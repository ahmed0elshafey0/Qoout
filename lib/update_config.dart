/// Configure the public Google Drive share URL for qoout_update.json here.
/// The file must be shared as "Anyone with the link – Viewer".
/// Drive share links and browser-copied download links are normalized to a stable file-ID URL.
const String qooutUpdateManifestUrl = String.fromEnvironment(
  'QOOUT_UPDATE_MANIFEST_URL',
  defaultValue: 'https://drive.google.com/file/d/1XRDLQURRBkFqavngDKyd_ixwyMLdGkBB/view?usp=sharing',
);

bool get qooutUpdateIsConfigured =>
    qooutUpdateManifestUrl.isNotEmpty &&
    !qooutUpdateManifestUrl.contains('REPLACE_WITH_');
