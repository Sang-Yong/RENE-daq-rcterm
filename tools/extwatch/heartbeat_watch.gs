/** @OnlyCurrentDoc */
// ---------------------------------------------------------------------
//  RENE DAQ -- PC 밖에서 보는 장치 (구글 쪽, 2026-12-28). 문서 : 저장소 docs/EXTWATCH.md
//
//  이 파일을 heartbeat 스프레드시트의 '확장 프로그램 -> Apps Script' 에 통째로 붙여 넣고 setup() 을 한 번 실행한다.
//  그 뒤로는 구글 서버가 10 분마다 checkHeartbeat() 를 부른다 (DAQ PC · 사이트 망과 무관).
//
//  시트 (탭 DAQ_heartbeat)
//     A2 pc_epoch  B2 pc_time  C2 acq  D2 alerts  E2 mail  F2 summary_age_min  G2 seq  H2 schema   <- DAQ PC 가 5 분마다 쓴다
//     J2 gs_check_ms  K2 gs_check_time  L2 gs_state                                                <- 이 스크립트가 쓴다
//     N2 pause                                                                                     <- 사람이 쓴다 (사유를 적으면 무소식 메일 정지)
//
//  판정
//     무소식   A2 값이 STALE_MIN 분 넘게 안 바뀌면 메일 1 통, 이어지면 REALERT_H 시간마다, 다시 바뀌면 '돌아왔습니다' 1 통.
//              ★ 'A2 가 바뀌었는가' 만 본다 -- 바뀐 것을 본 시각은 구글 시계로 스크립트 속성에 둔다 (PC 시계가 틀려도 오보 · 누락 없음).
//              A2 가 한 번도 채워진 적이 없으면 알리지 않는다. N2 에 글자가 있으면 메일 없이 상태만 paused.
//     대신 전하기  소식은 오는데 E2 가 blocked 로 시작하거나 F2(감시 요약 나이)가 SUMMARY_STALE_MIN 분 이상이면 1 통,
//              이어지면 REALERT_H 시간마다, 풀리면 1 통. 그 밖의 알림은 PC 의 메일이 보낸다 -- 여기서 다시 보내지 않는다.
//
//  받는 사람 : 스크립트 속성 MAIL_TO (쉼표로 여러 명). 없으면 setup() 때 저장한 실행 계정 주소. ★ 주소를 이 파일에 적지 않는다.
//  하루 메일 상한 MAX_MAILS_PER_DAY(20) : 닿는 한 통에 안내를 붙이고 그날(KST)은 억제한다 (상태 전이는 계속).
//  함수 : setup() 설치 · uninstall() 트리거 삭제 · sendTestMails() 견본 메일 · checkHeartbeat() 트리거가 부르는 것
//  ★ 판단은 순수 함수 decide() 에 모았다 (저장소 tests/extwatch.test.sh 가 PC 에서 시험한다). 구글 서비스는 바깥 얇은 함수만 부른다.
// ---------------------------------------------------------------------

var EXTWATCH_CFG = {
  TAB: 'DAQ_heartbeat',
  STALE_MIN: 20,            // PC 는 5 분마다 쓴다 -- 세 번 놓친 뒤
  REALERT_H: 6,
  SUMMARY_STALE_MIN: 30,    // F2 : PC 의 감시 요약(chainwatch)이 이만큼 낡았으면 대신 전한다
  PREFIX: '[RENE DAQ·구글] ',
  TZ: 'Asia/Seoul',
  MAX_MAILS_PER_DAY: 20,    // 하루(KST) 메일 상한. 닿는 한 통에 안내를 붙이고 그날은 억제 (상태 전이는 계속)
  KST_OFFSET_MS: 9 * 3600000
};

// ---- 순수 판단 ---------------------------------------------------------
//  nowMs : 구글 시계 [ms] · row : A2..N2 (14 칸) · props : 스크립트 속성(문자열 사전) · cfg : EXTWATCH_CFG (+ fmt(ms) -> 문자열)
//  돌려줌 { props : 새 속성, mails : [{kind, subject, body}], cells : [J2, K2, L2] }
function decide(nowMs, row, props, cfg) {
  var p = {};
  var k;
  for (k in props) { if (Object.prototype.hasOwnProperty.call(props, k)) { p[k] = String(props[k]); } }
  var fmt = cfg.fmt || function (ms) { return String(ms); };
  var cell = function (i) { var v = (row && row.length > i) ? row[i] : ''; return (v === null || v === undefined) ? '' : String(v).trim(); };
  var a = cell(0), pcTime = cell(1), acq = cell(2), alerts = cell(3), mail = cell(4), sumAge = cell(5), pause = cell(13);
  var mails = [];
  var state = 'ok';
  var realertMs = cfg.REALERT_H * 3600000;
  var lines = function (head) {
    return head + '\n\n' +
      '마지막 소식 시각(PC) : ' + (pcTime || '-') + '\n' +
      '수집 상태           : ' + (acq || '-') + '\n' +
      '그때 알림 중이던 것 : ' + ((alerts && alerts !== '-') ? alerts : '없음') + '\n' +
      'PC 메일 경로        : ' + (mail || '-') + '\n' +
      '확인 시각(구글)     : ' + fmt(nowMs) + '\n\n' +
      '이 메일은 구글에서 직접 보냅니다 (DAQ PC 의 메일 경로와 무관합니다).\n' +
      'PC 쪽 상태 보기 : scripts/extwatch.sh --status   ·   문서 : docs/EXTWATCH.md';
  };

  if (!a && !p.A_SEEN) {
    return extwatchCap_(nowMs, p, mails, [nowMs, fmt(nowMs), 'empty'], cfg);
  }
  if (a && a !== p.A_SEEN) {
    p.A_SEEN = a;
    p.A_CHANGE_MS = String(nowMs);
    if (p.STATE === 'stale') {
      mails.push({ kind: 'back', subject: cfg.PREFIX + 'DAQ PC 소식이 돌아왔습니다',
        body: lines('DAQ PC 에서 다시 소식이 옵니다. 멎었던 동안의 일은 PC 쪽 기록(현장 작업 기록 · 감시 로그)으로 확인하십시오.') });
    }
    p.STATE = 'ok';
  }
  var changeMs = Number(p.A_CHANGE_MS || 0);
  var ageMin = changeMs ? Math.floor((nowMs - changeMs) / 60000) : 0;

  if (ageMin > cfg.STALE_MIN) {
    if (pause) {
      state = 'paused';
    } else {
      state = 'stale';
      var last = Number(p.STALE_LAST_MS || 0);
      if (p.STATE !== 'stale' || nowMs - last >= realertMs) {
        mails.push({ kind: 'stale', subject: cfg.PREFIX + 'DAQ PC 에서 ' + ageMin + ' 분째 소식이 없습니다' + (p.STATE === 'stale' ? ' (계속)' : ''),
          body: lines('DAQ PC 가 5 분마다 쓰던 한 줄이 ' + ageMin + ' 분째 바뀌지 않았습니다.\n' +
            'PC 전원(정전 · 쇼트) · 사이트 망 · PC 의 cron 가운데 하나가 멎었을 수 있습니다. 이 동안 PC 의 다른 알림은 못 나갑니다.\n' +
            '일부러 PC 를 끈 것이면 이 시트의 N2 칸에 사유를 적으면 이 메일이 멎습니다.') });
        p.STATE = 'stale';
        p.STALE_LAST_MS = String(nowMs);
      }
    }
    return extwatchCap_(nowMs, p, mails, [nowMs, fmt(nowMs), state], cfg);
  }

  // ---- 소식은 온다 : 대신 전하기 ----
  var kind = '';
  if (/^blocked/.test(mail)) {
    kind = 'mail';
  } else if (sumAge !== '' && !isNaN(Number(sumAge)) && Number(sumAge) >= cfg.SUMMARY_STALE_MIN) {
    kind = 'summary';
  }
  if (kind) {
    state = 'relay';
    var rlast = Number(p.RELAY_LAST_MS || 0);
    if (p.RELAY_STATE !== 'relay' || nowMs - rlast >= realertMs) {
      var what = kind === 'mail' ? 'PC 는 살아 있으나 메일이 막혀 있습니다' : 'PC 는 살아 있으나 감시 요약이 낡았습니다';
      var why = kind === 'mail'
        ? 'PC 의 메일 경로가 막혀(' + mail + ') PC 의 알림이 나가지 못하고 있습니다. 위 \'알림 중이던 것\' 이 그 사이 생긴 일입니다.\n' +
          'PC 쪽 : scripts/mailq-send.sh --status (인증 실패면 config/notify.params 의 앱 비밀번호)'
        : 'PC 의 감시 요약(chainwatch)이 ' + sumAge + ' 분 전 것입니다 -- PC 는 켜져 있으나 감시 cron 이 멎었을 수 있습니다.\n' +
          'PC 쪽 : scripts/chainwatch.sh --status ; crontab -l';
      mails.push({ kind: 'relay', subject: cfg.PREFIX + what + (p.RELAY_STATE === 'relay' ? ' (계속)' : ''), body: lines(why) });
      p.RELAY_STATE = 'relay';
      p.RELAY_LAST_MS = String(nowMs);
      p.RELAY_KIND = kind;
    }
  } else if (p.RELAY_STATE === 'relay') {
    mails.push({ kind: 'relay_clear', subject: cfg.PREFIX + 'PC 의 메일 · 감시 요약이 정상으로 돌아왔습니다',
      body: lines('앞서 알린 문제(' + (p.RELAY_KIND === 'mail' ? '메일 막힘' : '감시 요약 낡음') + ')가 풀렸습니다. 할 일은 없습니다.') });
    p.RELAY_STATE = 'ok';
  }
  return extwatchCap_(nowMs, p, mails, [nowMs, fmt(nowMs), state], cfg);
}

//  하루 메일 상한 (순수 함수, decide 가 부른다). 날짜는 nowMs + KST 오프셋으로 센다
function extwatchCap_(nowMs, p, mails, cells, cfg) {
  var cap = cfg.MAX_MAILS_PER_DAY || 20;
  var day = String(Math.floor((nowMs + (cfg.KST_OFFSET_MS || 0)) / 86400000));
  if (p.MAIL_DAY !== day) { p.MAIL_DAY = day; p.MAIL_COUNT = '0'; }
  var n = Number(p.MAIL_COUNT || 0);
  var out = [];
  for (var i = 0; i < mails.length; i++) {
    if (n >= cap) { continue; }                         // 그날은 억제
    n += 1;
    if (n === cap) {
      mails[i].body += '\n\n※ 오늘(KST) 이 장치의 메일이 하루 상한(' + cap + ' 통)에 닿았습니다. 오늘은 더 보내지 않습니다 -- 상태는 시트 L2 칸에서 보십시오.';
    }
    out.push(mails[i]);
  }
  p.MAIL_COUNT = String(n);
  return { props: p, mails: out, cells: cells };
}

// ---- 구글 서비스를 부르는 얇은 함수들 --------------------------------------
function extwatchFmt_(ms) {
  return Utilities.formatDate(new Date(ms), EXTWATCH_CFG.TZ, 'yyyy-MM-dd HH:mm:ss') + ' KST';
}

function extwatchRecipients_(props) {
  return props.getProperty('MAIL_TO') || props.getProperty('OWNER_MAIL') || '';
}

function checkHeartbeat() {
  var cfg = {};
  var k;
  for (k in EXTWATCH_CFG) { cfg[k] = EXTWATCH_CFG[k]; }
  cfg.fmt = extwatchFmt_;
  var sh = SpreadsheetApp.getActiveSpreadsheet().getSheetByName(cfg.TAB);
  if (!sh) { throw new Error('탭 ' + cfg.TAB + ' 이 없습니다 (PC 에서 scripts/extwatch.sh --init)'); }
  var sp = PropertiesService.getScriptProperties();
  //  ★ 받는 사람이 없으면 조용히 지나가지 않는다 -- 던지면 구글이 실패 요약 메일을 보내고 J2 가 멎어 PC 의 gs_stale 로도 드러난다.
  //    decide() 앞에서 던져 상태가 앞서 나가지 않게 한다
  var to = extwatchRecipients_(sp);
  if (!to) { throw new Error('받는 사람이 없습니다 -- 스크립트 속성 MAIL_TO 를 넣으십시오 (setup() 이 실행 계정 주소를 못 읽었습니다)'); }
  var row = sh.getRange('A2:N2').getValues()[0];
  var res = decide(Date.now(), row, sp.getProperties(), cfg);
  for (var i = 0; i < res.mails.length; i++) {
    MailApp.sendEmail(to, res.mails[i].subject, res.mails[i].body);
  }
  var keep = ['A_SEEN', 'A_CHANGE_MS', 'STATE', 'STALE_LAST_MS', 'RELAY_STATE', 'RELAY_LAST_MS', 'RELAY_KIND', 'MAIL_DAY', 'MAIL_COUNT'];
  for (var j = 0; j < keep.length; j++) {
    if (res.props[keep[j]] !== undefined) { sp.setProperty(keep[j], res.props[keep[j]]); }
  }
  sh.getRange('J2:L2').setValues([res.cells]);
}

function setup() {
  //  ★ 맨 앞 : 동의 화면은 항목별로 고를 수 있어(granular consent) 일부만 승인되면 트리거 실행이
  //    'Authorization is required to perform that action.' 으로 실패한다. 트리거를 만드는 이 함수에서 모든 권한을 요구한다.
  //    (checkHeartbeat 에는 넣지 않는다 -- 트리거 실행에서는 동의 창을 띄울 수 없다)
  ScriptApp.requireAllScopes(ScriptApp.AuthMode.FULL);
  //  트리거를 만들기 전에 탭 · 받는 사람부터 확인한다 (없으면 뜻이 분명한 오류로 멈춘다)
  var sh = SpreadsheetApp.getActiveSpreadsheet().getSheetByName(EXTWATCH_CFG.TAB);
  if (!sh) { throw new Error('탭 ' + EXTWATCH_CFG.TAB + ' 이 없습니다 -- PC 에서 먼저 scripts/extwatch.sh --init 을 실행하십시오'); }
  var sp = PropertiesService.getScriptProperties();
  var me = '';
  try { me = Session.getEffectiveUser().getEmail() || ''; } catch (e) { me = ''; }
  if (me) { sp.setProperty('OWNER_MAIL', me); }
  var to = extwatchRecipients_(sp);
  if (!to) { throw new Error('받는 사람을 정하지 못했습니다 -- 실행 계정 주소를 읽지 못했으니 스크립트 속성 MAIL_TO 를 넣고 setup 을 다시 실행하십시오'); }
  uninstall();
  ScriptApp.newTrigger('checkHeartbeat').timeBased().everyMinutes(10).create();
  sh.getRange('J1:N1').setValues([['gs_check_ms', 'gs_check_time', 'gs_state', '', 'pause']]);
  {
    MailApp.sendEmail(to, EXTWATCH_CFG.PREFIX + 'PC 밖에서 보는 장치를 설치했습니다',
      '이 스프레드시트의 탭 ' + EXTWATCH_CFG.TAB + ' 을 구글이 10 분마다 확인합니다.\n\n' +
      '오는 메일\n' +
      ' - DAQ PC 에서 ' + EXTWATCH_CFG.STALE_MIN + ' 분 넘게 소식이 없으면 1 통, 이어지면 ' + EXTWATCH_CFG.REALERT_H + ' 시간마다, 돌아오면 1 통\n' +
      ' - 소식은 오는데 PC 의 메일이 막혀 있거나 감시 요약이 ' + EXTWATCH_CFG.SUMMARY_STALE_MIN + ' 분 넘게 낡았으면 1 통, 풀리면 1 통\n\n' +
      '받는 사람 : 스크립트 속성 MAIL_TO (없으면 이 계정). 일부러 PC 를 끌 때는 N2 칸에 사유를 적습니다.\n' +
      '끄려면 uninstall() 을 실행합니다. 문서 : 저장소 docs/EXTWATCH.md');
  }
  checkHeartbeat();
}

function uninstall() {
  var ts = ScriptApp.getProjectTriggers();
  for (var i = 0; i < ts.length; i++) {
    if (ts[i].getHandlerFunction() === 'checkHeartbeat') { ScriptApp.deleteTrigger(ts[i]); }
  }
}

function sendTestMails() {
  var sp = PropertiesService.getScriptProperties();
  var to = extwatchRecipients_(sp);
  if (!to) { throw new Error('받는 사람이 없습니다 (스크립트 속성 MAIL_TO 또는 setup())'); }
  var cfg = {};
  var k;
  for (k in EXTWATCH_CFG) { cfg[k] = EXTWATCH_CFG[k]; }
  cfg.fmt = extwatchFmt_;
  var t0 = Date.now();
  var row = [String(Math.floor(t0 / 1000)), '(견본)', 'run 0000 · running · sub 0 · 0.0 Hz', '-', 'ok', 0, 1, 1, '', '', '', '', '', ''];
  var r1 = decide(t0, row, {}, cfg);
  var r2 = decide(t0 + 30 * 60000, row, r1.props, cfg);              // 30 분 무소식
  row[0] = String(Math.floor(t0 / 1000) + 1800);
  var r3 = decide(t0 + 31 * 60000, row, r2.props, cfg);              // 돌아옴
  var all = r2.mails.concat(r3.mails);
  for (var i = 0; i < all.length; i++) {
    MailApp.sendEmail(to, '[견본] ' + all[i].subject, '※ 시험용 견본입니다. 실제 사건이 아닙니다.\n\n' + all[i].body);
  }
}
