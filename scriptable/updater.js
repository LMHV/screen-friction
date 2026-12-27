// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: gray; icon-glyph: cloud-download-alt;
// screen-friction-updater — descarga la última versión de screen-friction desde GitHub

const RAW_URL =
  'https://raw.githubusercontent.com/LMHV/screen-friction/main/dist/screen-friction.js';
const TARGET_FILENAME = 'screen-friction.js';

function getFileManagerAndDir() {
  try {
    const icloud = FileManager.iCloud();
    const dir = icloud.documentsDirectory();
    return { fm: icloud, dir };
  } catch (_) {
    const local = FileManager.local();
    return { fm: local, dir: local.documentsDirectory() };
  }
}

async function showAlert(title, message) {
  const alert = new Alert();
  alert.title = title;
  alert.message = message;
  alert.addAction('OK');
  await alert.present();
}

async function main() {
  try {
    const req = new Request(RAW_URL + '?t=' + Date.now());
    const code = await req.loadString();
    const status = req.response && req.response.statusCode;

    if (status && (status < 200 || status >= 300)) {
      throw new Error('HTTP ' + status + ' al descargar desde GitHub.');
    }

    if (
      !code ||
      !code.includes('Variables used by Scriptable') ||
      !code.includes('screen-friction')
    ) {
      throw new Error('El archivo descargado no parece ser screen-friction.js.');
    }

    const { fm, dir } = getFileManagerAndDir();
    const dest = fm.joinPath(dir, TARGET_FILENAME);
    fm.writeString(dest, code);

    const kb = (code.length / 1024).toFixed(1);
    await showAlert(
      'Actualizado',
      'screen-friction.js guardado correctamente (' + kb + ' KB).',
    );
  } catch (err) {
    const msg = err && err.message ? err.message : String(err);
    await showAlert('Error al actualizar', msg);
  } finally {
    Script.complete();
  }
}

main();
