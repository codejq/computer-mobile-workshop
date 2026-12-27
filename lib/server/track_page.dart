import 'dart:convert';
import 'dart:io';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../strings.dart';

/// The repair status page the customer opens from the QR code on their
/// intake receipt, on the shop's Wi-Fi: where the repair stands, the quote
/// line by line with buttons to approve it, and what is due when it is ready.
/// It needs no pairing code; the job card's tracking code (8 random
/// letters and digits) is the key, and the page shows nothing else.
class TrackPage {
  TrackPage._();

  static bool handles(String path) => path == '/t' || path.startsWith('/t/');

  /// Serves GET /t/CODE (the page), GET /t/CODE/data (its JSON) and
  /// POST /t/CODE/answer (the customer's answer to the quote).
  static Future<void> handle(HttpRequest req) async {
    final res = req.response;
    res.headers.set('Cache-Control', 'no-store');
    final parts = req.uri.pathSegments;
    final code = parts.length > 1 ? parts[1].toUpperCase() : '';
    final j = code.length >= 6 ? await Db.jobByTrack(code) : null;
    if (parts.length == 2 && req.method == 'GET') {
      res.headers.contentType = ContentType.html;
      res.write(page(lang: app.lang, code: code));
      return;
    }
    res.headers.contentType = ContentType.json;
    if (j == null) {
      await req.drain<void>();
      res.statusCode = HttpStatus.notFound;
      res.write(jsonEncode({'error': 'not_found'}));
      return;
    }
    if (parts.length == 3 && parts[2] == 'data' && req.method == 'GET') {
      res.write(jsonEncode(await data(j)));
      return;
    }
    if (parts.length == 3 && parts[2] == 'answer' && req.method == 'POST') {
      final body = jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>;
      final ids = {for (final x in (body['approved'] as List? ?? const [])) (x as num).toInt()};
      final ok = await Db.answerQuote(j.id!, ids);
      if (!ok) {
        res.statusCode = HttpStatus.conflict;
        res.write(jsonEncode({'error': 'answered'}));
        return;
      }
      res.write(jsonEncode(await data((await Db.job(j.id))!)));
      return;
    }
    await req.drain<void>();
    res.statusCode = HttpStatus.notFound;
    res.write(jsonEncode({'error': 'not_found'}));
  }

  /// What the page shows of a job card. The customer's own phone and the
  /// device's full serial stay out: the page shows the last digits only.
  static Future<Map<String, Object?>> data(Job j) async {
    final (tax, total) = app.applyTax(j.warranty ? 0 : j.approvedTotal);
    final (qtax, quote) = app.applyTax(j.estimate);
    final sale = j.saleId == null ? null : await Db.sale(j.saleId!);
    final serial = j.serial ?? '';
    String money(num v) => app.money(v);
    return {
      'store': app.storeName.isEmpty ? app.t('app') : app.storeName,
      'phone': app.storePhone,
      'ticket': j.ticket,
      'device': j.gadgetTitle ?? '',
      'serial': serial.length > 4 ? '…${serial.substring(serial.length - 4)}' : serial,
      'name': (j.partyName ?? '').split(' ').first,
      'status': j.status,
      'steps': Job.steps,
      'late': j.isLate(),
      'unrepairable': j.unrepairable,
      'promised': j.promisedAt == null ? null : app.dateTime(j.promisedAt!),
      'checkedIn': app.dateTime(j.date),
      'diagnosis': j.status == 'received' ? null : j.diagnosis,
      'canAnswer': j.status == 'approval' && j.approvedAt == null && j.items.isNotEmpty,
      'answered': j.approvedAt != null,
      'items': [
        for (final it in j.items)
          {
            'id': it.id,
            'name': it.name,
            'qty': app.number(it.qty),
            'total': money(it.total),
            'value': it.total,
            'approved': it.approved,
          }
      ],
      'quote': money(quote),
      'quoteTax': qtax > 0 ? money(qtax) : null,
      'total': money(total),
      'tax': tax > 0 ? money(tax) : null,
      'due': sale == null ? null : money(sale.due),
      'paid': sale != null && sale.due <= 0.004,
      'taxRate': app.taxMode == TaxMode.exclusive ? app.taxRate : 0,
      'currency': app.currency,
      'decimals': app.decimals,
    };
  }

  /// The words of the page in both languages; the customer can switch.
  static Map<String, Map<String, String>> _text() => {
        for (final l in const ['en', 'ar'])
          l: {
            for (final k in const [
              't_title', 't_device', 't_checked_in', 't_promised', 't_diagnosis', 't_quote', 't_approve_all',
              't_approve_sel', 't_decline', 't_answered', 't_total', 't_due', 't_paid', 't_not_found', 't_lang',
              't_refresh', 't_call', 't_unrepairable', 't_thanks', 't_tax', 't_late', 't_ready_now',
              'js_received', 'js_diagnosis', 'js_approval', 'js_repair', 'js_parts', 'js_ready', 'js_delivered',
            ])
              k: S.t(l, k),
          }
      };

  /// The page itself: plain HTML and a little script, with no internet needed.
  static String page({required String lang, required String code}) {
    final config = jsonEncode({'lang': lang, 'code': code, 'text': _text()}).replaceAll('<', r'\u003c');
    return '''<!doctype html>
<html lang="$lang" dir="${lang == 'ar' ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#1E40AF">
<title>Quantum Fix</title>
<style>
:root{--brand:#1E40AF;--brand2:#0891B2;--bg:#F3F6FB;--ink:#16213A;--muted:#64748B;--line:#E2E8F0;--ok:#15803D;--warn:#B45309;--bad:#B91C1C}
*{box-sizing:border-box}
body{margin:0;font-family:"Segoe UI",Tahoma,Roboto,"Noto Sans Arabic",Arial,sans-serif;background:var(--bg);color:var(--ink)}
header{background:linear-gradient(135deg,#0B1B3F,var(--brand) 55%,var(--brand2));color:#fff;padding:20px 16px 26px;border-radius:0 0 28px 28px}
header .row{display:flex;align-items:center;gap:10px}
header h1{margin:0;font-size:21px}
header .sub{opacity:.85;font-size:14px;margin-top:4px}
.lang{margin-inline-start:auto;background:rgba(255,255,255,.18);border:0;color:#fff;border-radius:20px;padding:6px 12px;font-size:14px}
.card{background:#fff;margin:14px 12px;padding:16px;border-radius:20px;border:1px solid var(--line)}
.big{font-size:28px;font-weight:800;color:var(--brand);margin:2px 0}
.muted{color:var(--muted);font-size:14px}
.kv{display:flex;justify-content:space-between;gap:10px;padding:5px 0;font-size:15px}
.kv b{text-align:end}
.steps{display:flex;gap:4px;margin:14px 0 6px}
.step{flex:1;text-align:center;font-size:11px;color:var(--muted)}
.step i{display:block;height:8px;border-radius:6px;background:var(--line);margin-bottom:6px}
.step.on i{background:var(--brand2)}.step.now i{background:var(--brand)}.step.now{color:var(--ink);font-weight:700}
.pill{display:inline-block;border-radius:14px;padding:4px 12px;font-weight:700;font-size:14px;background:#E0E7FF;color:var(--brand)}
.pill.ready{background:#DCFCE7;color:var(--ok)}.pill.bad{background:#FEE2E2;color:var(--bad)}.pill.warn{background:#FEF3C7;color:var(--warn)}
label.line{display:flex;gap:10px;align-items:center;padding:10px 0;border-bottom:1px solid var(--line);font-size:15px}
label.line span{flex:1}
label.line input{width:22px;height:22px;accent-color:var(--brand)}
.btn{display:block;width:100%;margin-top:12px;border:0;border-radius:16px;padding:15px;font-size:16px;font-weight:700;background:var(--brand);color:#fff;text-decoration:none;text-align:center}
.btn.ghost{background:#E0E7FF;color:var(--brand)}
.btn.no{background:#FEE2E2;color:var(--bad)}
.empty{text-align:center;padding:48px 16px;color:var(--muted)}
</style>
</head>
<body>
<header><div class="row"><div><h1 id="store"></h1><div class="sub" id="sub"></div></div><button class="lang" id="lang"></button></div></header>
<div id="app"></div>
<script>
const C = $config;
let L = localStorage.getItem('qlang') || C.lang, D = null, pick = null;
const T = k => (C.text[L] && C.text[L][k]) || C.text.en[k] || k;
const \$ = id => document.getElementById(id);
function el(tag, attrs, ...kids) { const e = document.createElement(tag); for (const k in attrs || {}) { if (k === 'class') e.className = attrs[k]; else if (k.startsWith('on')) e.addEventListener(k.slice(2), attrs[k]); else e.setAttribute(k, attrs[k]); } for (const c of kids) if (c != null) e.append(c.nodeType ? c : document.createTextNode(c)); return e; }
function kv(k, v) { return el('div', {class: 'kv'}, el('span', {class: 'muted'}, k), el('b', {}, v)); }
function setLang() { document.documentElement.lang = L; document.documentElement.dir = L === 'ar' ? 'rtl' : 'ltr'; \$('lang').textContent = T('t_lang'); }
\$('lang').onclick = () => { L = L === 'ar' ? 'en' : 'ar'; localStorage.setItem('qlang', L); setLang(); render(); };
async function load() {
  try { const r = await fetch('/t/' + C.code + '/data', {cache: 'no-store'}); D = r.ok ? await r.json() : null; } catch (e) { D = null; }
  if (D && pick === null) pick = new Set(D.items.filter(i => i.approved).map(i => i.id));
  render();
}
async function answer(ids) {
  const r = await fetch('/t/' + C.code + '/answer', {method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify({approved: ids})});
  D = r.ok ? await r.json() : D; if (r.ok) D.justAnswered = true; render();
}
function render() {
  setLang();
  const app = \$('app'); app.textContent = '';
  if (!D) { \$('store').textContent = T('t_title'); \$('sub').textContent = ''; app.append(el('div', {class: 'empty'}, T('t_not_found'))); return; }
  \$('store').textContent = D.store; \$('sub').textContent = T('t_title') + ' #' + D.ticket;
  const at = D.steps.indexOf(D.status === 'parts' ? 'repair' : D.status);
  const cls = D.unrepairable ? 'bad' : (D.status === 'ready' ? 'ready' : (D.late ? 'warn' : ''));
  const head = el('div', {class: 'card'},
    el('div', {class: 'muted'}, T('t_device')),
    el('div', {class: 'big'}, D.device || '—'),
    el('div', {class: 'muted'}, D.serial),
    el('div', {style: 'margin-top:10px'}, el('span', {class: 'pill ' + cls}, D.unrepairable ? T('t_unrepairable') : T('js_' + D.status))),
    el('div', {class: 'steps'}, ...D.steps.map((s, i) => el('div', {class: 'step' + (i < at ? ' on' : '') + (i === at ? ' now' : '')}, el('i'), T('js_' + s)))),
    kv(T('t_checked_in'), D.checkedIn),
    D.promised && D.status !== 'delivered' ? kv(T('t_promised'), D.promised + (D.late ? '  ·  ' + T('t_late') : '')) : null,
    D.status === 'ready' ? el('p', {}, T('t_ready_now')) : null);
  app.append(head);
  if (D.diagnosis) app.append(el('div', {class: 'card'}, el('div', {class: 'muted'}, T('t_diagnosis')), el('p', {style: 'margin:6px 0 0;font-size:16px'}, D.diagnosis)));
  if (D.items.length) {
    const q = el('div', {class: 'card'}, el('b', {}, T('t_quote')));
    for (const it of D.items) {
      const box = el('input', {type: 'checkbox'});
      box.checked = D.canAnswer ? pick.has(it.id) : it.approved;
      box.disabled = !D.canAnswer;
      box.onchange = () => { box.checked ? pick.add(it.id) : pick.delete(it.id); render(); };
      q.append(el('label', {class: 'line'}, box, el('span', {}, it.name + (it.qty !== '1' ? ' × ' + it.qty : '')), el('b', {}, it.total)));
    }
    if (D.canAnswer) {
      const sel = D.items.filter(i => pick.has(i.id)).reduce((a, i) => a + i.value, 0);
      const withTax = sel * (1 + (D.taxRate || 0) / 100);
      q.append(kv(T('t_total'), withTax.toFixed(D.decimals) + ' ' + D.currency));
      q.append(el('button', {class: 'btn', onclick: () => answer(D.items.map(i => i.id))}, T('t_approve_all') + '  ·  ' + D.quote));
      if (pick.size && pick.size < D.items.length) q.append(el('button', {class: 'btn ghost', onclick: () => answer([...pick])}, T('t_approve_sel')));
      q.append(el('button', {class: 'btn no', onclick: () => answer([])}, T('t_decline')));
    } else {
      if (D.tax) q.append(kv(T('t_tax'), D.tax));
      q.append(kv(T('t_total'), D.total));
      if (D.due !== null) q.append(kv(D.paid ? T('t_paid') : T('t_due'), D.paid ? D.total : D.due));
      if (D.answered || D.justAnswered) q.append(el('p', {class: 'muted'}, D.justAnswered ? T('t_thanks') : T('t_answered')));
    }
    app.append(q);
  }
  const foot = el('div', {class: 'card'});
  if (D.phone) foot.append(el('a', {class: 'btn ghost', href: 'tel:' + D.phone}, T('t_call') + '  ' + D.phone));
  foot.append(el('button', {class: 'btn ghost', onclick: load}, T('t_refresh')));
  app.append(foot);
}
load();
setInterval(() => { if (!D || !D.canAnswer) load(); }, 30000);
</script>
</body>
</html>''';
  }
}
