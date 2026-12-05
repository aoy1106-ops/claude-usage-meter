// Claude Code 使用量メーター（Mac の取得係）。launchd から5分おきに動く。
// macOS に最初から入っている仕組み（osascript の JavaScript・security・curl）だけで動く。
//   osascript -l JavaScript usagemeter.js <データを置くフォルダ>
// 1) キーチェーン "Claude Code-credentials" の claudeAiOauth.accessToken を読む
// 2) GET https://api.anthropic.com/api/oauth/usage（鍵は curl の標準入力で渡す＝プロセス一覧に出ない）
// 3) five_hour / seven_day の％とリセット時刻だけを latest.json に書く
// 4) gh にログイン済みなら secret gist（usage.json）を作る／更新する（ID は config.json）
// 鍵はメモリの中だけで使い、ファイル・ログ・引数には出さない。
ObjC.import('Foundation');

var API = 'https://api.anthropic.com/api/oauth/usage';
var PAGE = 'https://aoy1106-ops.github.io/claude-usage-meter/';
var GIST_FILE = 'usage.json';

function sh(path, args, input) {
  var t = $.NSTask.alloc.init;
  t.launchPath = path;
  t.arguments = args;
  var out = $.NSPipe.pipe, err = $.NSPipe.pipe, inp = $.NSPipe.pipe;
  t.standardOutput = out;
  t.standardError = err;
  t.standardInput = inp;
  t.launch;
  if (input != null) inp.fileHandleForWriting.writeData($(input).dataUsingEncoding($.NSUTF8StringEncoding));
  inp.fileHandleForWriting.closeFile;
  var o = out.fileHandleForReading.readDataToEndOfFile;
  var e = err.fileHandleForReading.readDataToEndOfFile;
  t.waitUntilExit;
  return {
    code: t.terminationStatus,
    out: $.NSString.alloc.initWithDataEncoding(o, $.NSUTF8StringEncoding).js || '',
    err: $.NSString.alloc.initWithDataEncoding(e, $.NSUTF8StringEncoding).js || ''
  };
}

function exists(p) { return $.NSFileManager.defaultManager.fileExistsAtPath(p); }

function readText(p) {
  var s = $.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null);
  return s.isNil() ? null : s.js;
}

function writeText(p, text) { // 一時ファイルに書いて置き換える（読みかけで壊れない）
  $(text).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null);
}

function readJson(p, dflt) {
  try { var t = readText(p); return t ? JSON.parse(t) : dflt; } catch (e) { return dflt; }
}

function pad(n) { return (n < 10 ? '0' : '') + n; }
function nowIso() {
  var d = new Date(), o = -d.getTimezoneOffset(), a = Math.abs(o);
  return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' +
    pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()) +
    (o >= 0 ? '+' : '-') + pad(Math.floor(a / 60)) + ':' + pad(a % 60);
}

function pick(b) {
  if (!b || typeof b !== 'object') return null;
  var u = b.utilization;
  return { pct: (u === null || u === undefined) ? null : Math.round(Number(u)), resets_at: b.resets_at || null };
}

function findGh(dir) {
  var c = ['/opt/homebrew/bin/gh', '/usr/local/bin/gh', dir + '/bin/gh'];
  for (var i = 0; i < c.length; i++) if (exists(c[i])) return c[i];
  return null;
}

function pushGist(dir, data) {
  var gh = findGh(dir);
  if (!gh) return 'gh_not_installed';
  if (sh(gh, ['auth', 'status'], null).code !== 0) return 'gh_not_logged_in（latest.json だけ更新）';
  var cfgPath = dir + '/config.json', cfg = readJson(cfgPath, {});
  var body = { files: {} };
  body.files[GIST_FILE] = { content: JSON.stringify(data, null, 2) };
  var args;
  if (cfg.gist_id) {
    args = ['api', '-X', 'PATCH', '/gists/' + cfg.gist_id, '--input', '-'];
  } else {
    body['public'] = false;
    body.description = 'Claude Code usage meter';
    args = ['api', '-X', 'POST', '/gists', '--input', '-'];
  }
  var r = sh(gh, args, JSON.stringify(body));
  if (r.code !== 0) {
    var lines = r.err.trim().split('\n');
    return 'gist_failed: ' + lines[lines.length - 1].slice(0, 200);
  }
  if (!cfg.gist_id) {
    cfg.gist_id = JSON.parse(r.out).id;
    writeText(cfgPath, JSON.stringify(cfg, null, 2) + '\n');
    writeText(dir + '/page-url.txt', PAGE + '#' + cfg.gist_id + '\n');
    return 'gist_created';
  }
  return 'gist_updated';
}

function log(dir, msg) {
  var p = dir + '/meter.log';
  var lines = (readText(p) || '').split('\n').filter(function (l) { return l; });
  lines.push(nowIso() + ' ' + msg);
  if (lines.length > 500) lines = lines.slice(-300); // 500行を超えたら後ろの300行だけ残す
  writeText(p, lines.join('\n') + '\n');
}

function run(argv) {
  var dir = argv[0];
  var latest = dir + '/latest.json';
  var prev = readJson(latest, {});
  var out = { five_hour: prev.five_hour || null, seven_day: prev.seven_day || null, updated_at: prev.updated_at || null };
  var status;
  var s = sh('/usr/bin/security', ['find-generic-password', '-s', 'Claude Code-credentials', '-w'], null);
  if (s.code !== 0) {
    out.error = 'keychain_read_failed';
    status = 'error keychain_read_failed（Claude Code に /login でログインし直す）';
  } else {
    var tok = null;
    try { tok = JSON.parse(s.out).claudeAiOauth.accessToken; } catch (e) { tok = null; }
    s = null;
    if (!tok) {
      out.error = 'credentials_format';
      status = 'error credentials_format（鍵の形が変わった見込み。usagemeter.js を新しくする）';
    } else {
      var r = sh('/usr/bin/curl', ['-sS', '--max-time', '20', '-H', '@-',
        '-H', 'anthropic-beta: oauth-2025-04-20', '-A', 'usage-meter/2.0',
        '-w', '\n%{http_code}', API], 'Authorization: Bearer ' + tok + '\n');
      tok = null;
      var nl = r.out.lastIndexOf('\n');
      var code = parseInt(r.out.slice(nl + 1), 10);
      if (r.code !== 0 || !code) {
        out.error = 'network';
        status = 'error network（次の5分でもう一度）';
      } else if (code === 401) {
        out.error = 'token_expired';
        status = 'error 401 鍵が期限切れ。Claude Code を一度開いて1回やりとりすると直る';
      } else if (code !== 200) {
        out.error = 'http_' + code;
        status = 'error http ' + code + '（次の5分でもう一度）';
      } else {
        try {
          var raw = JSON.parse(r.out.slice(0, nl));
          out = { five_hour: pick(raw.five_hour), seven_day: pick(raw.seven_day), updated_at: nowIso() };
          status = 'ok 5h=' + (out.five_hour && out.five_hour.pct) + '% 7d=' + (out.seven_day && out.seven_day.pct) + '%';
        } catch (e) {
          out.error = 'response_format';
          status = 'error response_format（返事の形が変わった見込み）';
        }
      }
    }
  }
  if (out.error) out.error_at = nowIso();
  writeText(latest, JSON.stringify(out, null, 2) + '\n');
  log(dir, status + ' | ' + pushGist(dir, out));
  return status;
}
