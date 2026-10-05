#!/usr/bin/env bash
# tests/parts/pipeline_family.sh - workflows/pipeline.js: 계열 자료, BLOCKED_ARCH 의미, 목표 사다리,
# 관측 채널, 검증 호출과 음성 시험, Build 준비(트리 복원·코어 패치·매체 판정), 회차 번호,
# kernel_alive 의 배너 근거(UART 는 "미검증"), 정지 시 검증 우회 건수, 커널 로그 경로, 콘솔 필터(NUL·비 UTF-8),
# 음성 콘솔과 실제 verify.py 의 접합, 토큰 파일의 칸 이름 대조, 계열 자료·템플릿 경로가 절대 경로이고
# 실제로 열리는가(P1), 아키텍처 도출과 BLOCKED_ARCH(P2), 커널 자산 적재(P3), 재개 시 회차 번호(P4),
# 관측 문서의 kernel_log·host_log(P5), 커널 태스크 정규식 파일(P6), 담당 열의 build(P7),
# BLOCKED_KO(P8), 머신 빌드 프롬프트의 선독(P9).
#
# pipeline.js 는 에이전트를 부르는 스크립트라 실제로는 돌릴 수 없다. 여기서는 node 로 같은 소스를
# 그대로 컴파일하고 `agent` 만 대본으로 바꿔 끝까지 돌린다 (플러그인 저장소에 이런 하니스가 없어
# 이 파일이 만든다). 확인하는 것은 세 층이다.
#   1. 정적: 문법, smoke.sh 가 고정한 문자열, 위임 지점 수(위임 프롬프트마다 계열 자료 줄이 있는가),
#      소스에 기기 값(주소)이 없는가.
#   2. 시뮬레이션: 에이전트 대본으로 파이프라인 전체를 돌려 프롬프트·정지·판정·보고를 확인한다.
#   3. 실행: 파이프라인이 낸 셸 명령 자체를 가짜 플러그인 폴더(진짜 py.sh)와 임시 워크스페이스에서
#      실제로 실행한다 (음성 시험, verify 인자, 표지 파일, 매체 판정, 메모리 덤프 영역 도출).
# 그리고 변조: pipeline.js 의 약속 하나씩을 일부러 깨뜨린 사본에 같은 시험을 돌려, 시험이 그것을
# 잡는지 본다 (잡지 못하면 시험이 아무것도 지키지 않는 것이다).
#
# 실제 펌웨어·QEMU 는 쓰지 않는다. 실제 프로필(family_kit.py)과 memdump_observe.py 만 읽는다.
# 사용: bash tests/parts/pipeline_family.sh        (node 필요)
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

# smoke.sh 가 이 파일을 source 하므로 변수는 지역으로 둔다 (다른 절의 변수를 덮지 않는다)
pf_main() {
    local PF PJ N_PASS N_FAIL line what detail rest m out n_total MUTS running
    PJ="$REPO/workflows/pipeline.js"
    PF="$ROOT/pipeline_family"; rm -rf "$PF"; mkdir -p "$PF"
    export PYTHONDONTWRITEBYTECODE=1        # 시험이 저장소 안에 .pyc 를 남기지 않게

    hdr "pipeline 1. 문법과 파일"
    if ! command -v node >/dev/null 2>&1; then
        ok "SKIP node 가 없어 파이프라인 시뮬레이션을 건너뜁니다 (이 플러그인의 워크플로 런타임이 node 계열이라 보통은 있습니다)"
        rm -rf "$PF"; return 0
    fi
    [ -f "$PJ" ] && ok "workflows/pipeline.js 가 있다" || { bad "workflows/pipeline.js 가 없다"; rm -rf "$PF"; return 0; }

    # --- 하니스와 시나리오 (임시 폴더에만 쓴다) ---
    cat > "$PF/harness.js" <<'PF_HARNESS_JS'
// harness.js <pipeline.js> <repo> - runs workflows/pipeline.js against a scripted `agent`.
const fs = require('fs')
const path = require('path')
const { execFileSync } = require('child_process')

function load(pipelinePath, mutations) {
  let src = fs.readFileSync(pipelinePath, 'utf8').replace(/^export const meta/m, 'const meta')
  for (const m of mutations || []) {
    const next = typeof m === 'function' ? m(src) : (src.includes(m[0]) ? src.replace(m[0], m[1]) : src)
    if (next === src) { console.log('FAIL mutation did not apply (the code it targets has moved): ' + (typeof m === 'function' ? m.toString().slice(0, 60) : m[0].slice(0, 60))); process.exit(0) }
    src = next
  }
  const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
  const f = new AsyncFunction('args', 'log', 'agent', 'phase', 'budget', src)
  f.source = src                      // what was actually compiled (mutations included): static checks read this
  return f
}

/* run(pipeline, args, respond) -> { result, calls, logs } ; respond(call) returns the
 * structured answer for that call (undefined -> a generic "ok"). */
async function run(fn, args, respond) {
  const calls = [], logs = [], phases = []
  const agent = async (prompt, opts = {}) => {
    const call = { prompt, opts, label: opts.label ?? '', agentType: opts.agentType ?? null,
                   isShell: prompt.startsWith('Run the following commands exactly'), n: calls.length }
    calls.push(call)
    const r = await respond(call, calls)
    return r === undefined ? { ok: true } : r
  }
  let result, error = null
  try {
    result = await fn(args, m => logs.push(String(m)), agent, p => phases.push(p), { spent: () => 0 })
  } catch (e) { error = e }
  return { result, error, calls, logs, phases }
}

function realKit(repo, family) {
  try {
    return JSON.parse(execFileSync('python3', [path.join(repo, 'scripts', 'family_kit.py'), family],
      { encoding: 'utf8' }))
  } catch (e) { return JSON.parse(e.stdout || '{"error":"unreadable"}') }
}

module.exports = { load, run, realKit }
PF_HARNESS_JS
    cat > "$PF/scenarios.js" <<'PF_SCENARIOS_JS'
// scenarios.js <repo> - scripted runs of workflows/pipeline.js. Prints "PASS|FAIL <what>" lines.
const path = require('path')
const { load, run, realKit } = require('./harness.js')

const repo = process.argv[2]
const PJ = process.env.PIPELINE_JS || path.join(repo, 'workflows', 'pipeline.js')
const MUT = process.env.SBOOT_MUTATE || ''
// Each mutation breaks ONE promise of the pipeline; the scenarios below must notice.
const MUTATIONS = {
  'classifier-without-family-kit': [["familyContext() +\n    channelStateText() +\n    channelsText(obs, round) +\n    (guestResetNoKernel", "channelStateText() +\n    channelsText(obs, round) +\n    (guestResetNoKernel"]],
  'abort-round-counted-twice': [["    // No `round++` here:", "    round++\n    // No `round++` here:"]],
  'reached-goals-overreports': [["reached_goals: goals.filter(g => observedRungs.has(g)),\n  passed_over", "reached_goals: goals.slice(0, goalIndex),\n  passed_over"]],
  'surface-none-is-a-static-blocker': [["if (prior?.arch_supported === false) blockers.push(archBlocker())", "if (prior?.arch_supported === false) blockers.push(archBlocker())\nif (String(prior?.bl_surface ?? '').toLowerCase() === 'none') blockers.push(['BLOCKED_NO_INPUT_PATH', 'x'])"]],
  'arm32-alone-blocks': [["if (prior?.arch_supported === false) blockers.push(archBlocker())", "if (prior?.arch_supported === false || arch === 'arm32') blockers.push(archBlocker())"]],
  'negative-console-saved-as-a-round': [['> "$WD/07_logs/avb_negative.txt"', '> "$WD/07_logs/console_$N.txt"']],
  'script-bypass-count-ignored': [["Math.max(Number(stage1?.verify_bypass?.count ?? 0),", "Math.max(0 * Number(stage1?.verify_bypass?.count ?? 0),"]],
  'unprovable-tree-is-built-on': [["if (!treeReset || treeReset.exit_code !== 0) {", "if (false) {"]],
  'host-lines-read-as-bootloader': [src => { const i = src.indexOf('function derivePlanCmd'); const t = "guestLinesCmd('$CON', '$GUEST')"; const j = src.indexOf(t, i); return j < 0 ? src : src.slice(0, j) + "'cp \"$CON\" \"$GUEST\"; GRC=0\\n'" + src.slice(j + t.length) }],
  'kernel-metrics-always-recorded': [["...(fp?.kernel_uniq != null\n      ? [`fp_klast", "...(true\n      ? [`fp_klast"]],
  'negative-test-before-a-passing-stage-1': [["stage1?.verdict === 'VERIFIED') {\n  log(`[검증] 음성 시험", "true) {\n  log(`[검증] 음성 시험"]],
  'verify-trace-not-passed': [['if [ -n "$TRACE" ]; then set -- "$@" --trace "$TRACE"; fi', ':']],
  // fix stage: one promise each of the findings that were confirmed
  'uart-alive-reads-as-banner-observed': [["  if (ev.via === 'banner') return 'observed'\n  return 'unverified'", "  return 'observed'"]],
  'stop-reports-no-verification-bypass': [['rung_states: rungStates(goals, observedRungs, stopBypass.count ?? 0)', 'rung_states: rungStates(goals, observedRungs, 0)']],
  'round-cap-reports-no-verification-bypass': [['rung_states: rungStates(goals, observedRungs, capBypass.count ?? 0)', 'rung_states: rungStates(goals, observedRungs, 0)']],
  'stop-journal-counts-the-advanced-index': [['도달 ${observedCount()}/${goals.length} · 회차 ${round}', '도달 ${goalIndex}/${goals.length} · 회차 ${round}']],
  'kernel-log-path-not-given': [["if (kernelLog && (named('kernel_log') || memdumpPlanKnown || ch?.kernel_lines > 0)) {", "if (false) {"]],
  'guest-filter-reads-console-as-text': [['LC_ALL=C grep -a -v -E', 'grep -v -E']],
  'negative-console-keeps-kernel-timestamps': [src => src.replace(/LC_ALL=C sed -E '[^']*' "\$WD\/07_logs\/kernel_\$N\.log"/, 'cat "$WD/07_logs/kernel_$N.log"')],
  'token-names-never-checked': [["if (stageRungEntries.length) {\n  let tokenAnswer", "if (false) {\n  let tokenAnswer"]],
  // the guide pass: one promise each of P1-P9
  'family-lines-relative': [["familyKnowledge.map(abs).join(', ')", "familyKnowledge.join(', ')"]],
  'detected-arch-ignored': [["if (exitOk && ARCHES.includes(found)) {", "if (false) {"]],
  'unknown-arch-never-blocks': [["if (why) blockers.push(archBlocker(why))", "if (false) blockers.push(archBlocker(why))"]],
  'explicit-arch-derived-anyway': [["const archGiven = ARCHES.includes(archInput)", "const archGiven = false"]],
  'kernel-assets-never-staged': [["if (target !== 'F1') {\n  assetStaging = await shell(", "if (false) {\n  assetStaging = await shell("]],
  'staging-exit-4-reads-as-failure': [['4) STATE="partial";;', '4) STATE="failed";;']],
  'provisional-arch-kept-silently': [["if (archUnresolved) {\n  log(`[분석] 아키텍처는 도출되지 않았고", "if (false) {\n  log(`[분석] 아키텍처는 도출되지 않았고"]],
  'round-restarts-at-one': [["let round = roundBase ", "let round = 0 "]],
  'round-cap-counts-the-absolute-number': [["round - roundBase < ROUND_CAP) {", "round < ROUND_CAP) {"]],
  'round-base-ignores-the-logs': [['if [ -d "$WD/07_logs" ]; then', 'if false; then']],
  'round-base-counts-the-negative-range': [['LIM=${NEGATIVE_RUN_BASE}', 'LIM=99999']],
  'null-kernel-log-becomes-a-path': [["const kernelLog = reported('kernel_log') ?", "const kernelLog = false ?"]],
  'kernel-task-regex-by-environment': [["write ${workdir}/kernel_task_regex.txt: its first", "set the KERNEL_TASK_REGEX environment variable: its first"]],
  'owner-column-excludes-build': [["literal word build. build is", "literal word none. none is"]],
  'ko-without-an-emitter': [["if (target !== 'F1' && String(prior?.storage_driver?.form ?? '').toLowerCase() === 'absent') {", "if (false) {"]],
  'build-prompt-not-told-to-read': [["READ FIRST. Before you write", "NOTE. Before you write"]],
  'run-schema-lacks-the-log-fields': [["    kernel_log: { type: ['string', 'null'] },\n", ""]],
  'plugin-root-trailing-slash-kept': [["String(PLUGIN).replace(/\\/+$/, '')", "String(PLUGIN)"]],
  'registry-and-templates-relative': [src => src.split("abs('fixers/registry.yaml')").join("'fixers/registry.yaml'").split("abs('templates/machine_mixed_arch.c.tmpl')").join("'templates/machine_mixed_arch.c.tmpl'")],
  'blocked-asset-hides-the-staging': [["`적재 결과: ${assetStagingText(assetStaging)}. ` +\n", ""]],
}
const fn = load(PJ, MUTATIONS[MUT] || null)
if (MUT && !MUTATIONS[MUT]) { console.log('FAIL unknown mutation ' + MUT); process.exit(0) }
const out = []
const check = (what, ok, detail) => out.push((ok ? 'PASS ' : 'FAIL ') + what + (ok ? '' : ' :: ' + String(detail ?? '').replace(/\s*\n\s*/g, ' / ').slice(0, 300)))
const has = (s, t) => typeof s === 'string' && s.includes(t)


const fs = require('fs')
const os = require('os')
const { spawnSync } = require('child_process')
const TMPROOT = process.env.SBOOT_TEST_TMP || os.tmpdir()
const tmpdirs = []
const mktmp = name => { const d = fs.mkdtempSync(path.join(TMPROOT, name + '.')); tmpdirs.push(d); return d }
const W = (f, t) => { fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, t) }
/* the command a shell() call asked an agent to run: the ```bash block of its prompt */
const cmdOf = call => { const a = call.prompt.indexOf('```bash\n') + 8, b = call.prompt.lastIndexOf('\n```'); return call.prompt.slice(a, b) }
const sh = (cmd, cwd, env) => spawnSync('bash', ['-c', cmd], { cwd, encoding: 'utf8', env: Object.assign({}, process.env, env || {}) })
/* every shell command the pipeline emitted must at least parse as bash - and so must the
 * script inside each heredoc the command wraps */
function bashSyntax(call) {
  const cmd = cmdOf(call)
  const errs = []
  let r = spawnSync('bash', ['-n'], { input: cmd, encoding: 'utf8' })
  if (r.status !== 0) errs.push(r.stderr)
  const m = /<<'SBOOT_SH'[^\n]*\n([\s\S]*)\nSBOOT_SH/.exec(cmd)
  if (m) { r = spawnSync('bash', ['-n'], { input: m[1], encoding: 'utf8' }); if (r.status !== 0) errs.push(r.stderr) }
  return errs.join('\n')
}
/* a plugin tree with the REAL py.sh / wsl_bridge.sh and stand-in scripts, so a command the
 * pipeline emitted can be executed for real without a QEMU */
function fakePlugin(extra) {
  const d = mktmp('plug')
  fs.mkdirSync(path.join(d, 'scripts'), { recursive: true })
  fs.mkdirSync(path.join(d, '.claude-plugin'), { recursive: true })
  for (const f of ['py.sh', 'wsl_bridge.sh']) fs.copyFileSync(path.join(repo, 'scripts', f), path.join(d, 'scripts', f))
  W(path.join(d, '.claude-plugin', 'plugin.json'), '{\n  "name": "x",\n  "version": "9.9.9"\n}\n')
  for (const [f, t] of Object.entries(extra || {})) { W(path.join(d, 'scripts', f), t); fs.chmodSync(path.join(d, 'scripts', f), 0o755) }
  return d
}

const KIT = realKit(repo, 'mediatek')
// the pipeline hands agents ABSOLUTE paths (the plugin root joined with family_kit.py's relative ones);
// BASE_ARGS names '/plug' as the plugin root
const plugAbs = p => '/plug/' + p
const FAM_LINE = 'Family knowledge: ' + (KIT.knowledge || []).map(plugAbs).join(', ')
const RB_LINE = 'Runbook: ' + (KIT.runbook ? plugAbs(KIT.runbook) : '(none)')
const COMMON = ['knowledge/faults_unified.md', 'knowledge/faults_storage.md', 'knowledge/kernel_gates.md']
const OK = { ok: true }
function mkObs(o = {}) {
  return Object.assign({
    run_ok: true, run_fault: false, milestone: 'none', milestones_reached: [], injected: false,
    exceptions: 0, console_bytes: 500, console_uniq: 10, origin_type: 'none', origin_esr: 'none',
    origin_far: 'none', origin_elr: 'none', origin_block: '', timeout_bound: false,
    input_starved: false, rx_reported: false, rx_served: null, rx_polls: null,
    storage_partition_table: 'unknown', console: '/c', summary: '/s', trace: '/trace/run.log',
    stop: false, stop_reason: null, stall_count: 0, escalate_to_analyst: false,
    suspect_prior_bypass: false, best_milestone: null, best_progress: {}, tried_changes: [],
    futile_changes: 0, needs_layer_review: false, channels: { uart_bytes: 500, kernel_lines: 0, host_lines: 0 },
    kernel_alive_evidence: null, guest_reset_signal: false, kernel_uniq: null, kernel_last_time: null,
  }, o)
}
const MT_STAGES = [
  { name: 'preloader', arch: 'aarch32', origin: 'container', state: 'exec', entry_pc: '0x201004', confidence: 'cross_checked' },
  { name: 'bl31', arch: 'aarch64', origin: 'handoff', state: 'exec', entry_pc: '0x48c03000', confidence: 'observed' },
  { name: 'lk', arch: 'aarch32', origin: 'medium', state: 'exec', entry_pc: '0x48200000', confidence: 'cross_checked' },
]
const A64_STAGE = { name: 'preloader', arch: 'aarch64', origin: 'container', state: 'exec', entry_pc: '0x100', confidence: 'derived' }
const MT_PRIOR = { new_facts_count: 3, undetermined_count: 0, carve_is_full: true, assets_ok: true,
  arch_supported: true, bl_surface: 'none', stages: MT_STAGES }

function responder(cfg) {
  const family = cfg.family ?? 'mediatek'
  return async (call) => {
    const L = call.label
    let m
    if (cfg.override) { const r = await cfg.override(call); if (r !== undefined) return r }
    if (L === 'check-version') return { ok: true, state: 'ok' }
    if (L === 'check-env') return { ok: true, os: 'darwin' }
    if (L === 'family-kit') return ('kit' in cfg) ? cfg.kit : realKit(repo, family)
    // P2: stage_map.py --detect-arch; P3: extract_boot_assets.sh staging; P4: where a resumed workspace left off
    if (L === 'detect-arch') return ('detect' in cfg) ? cfg.detect : { arch: 'arm32', entry_signature: 'gfh', basis: ['synthetic basis line'], confidence: 'derived', exit_code: 0 }
    if (L === 'stage-assets') return ('assets' in cfg) ? cfg.assets : { staging: 'staged', exit_code: 0, image: true, dtb: true, initrd: true, super: false, super_source: 'none' }
    if (L === 'round-base') return ('roundBase' in cfg) ? (typeof cfg.roundBase === 'function' ? cfg.roundBase() : cfg.roundBase) : { last_round: 0, rounds_jsonl: 0, logs: 0 }
    if (L === 'analyze') return cfg.prior ?? MT_PRIOR
    if (L === 'milestone-token-check' || L === 'milestone-token-recheck') return (typeof cfg.tokens === 'function' ? cfg.tokens(L) : cfg.tokens) ?? { tokens_file: 'present', unknown_rungs: [], first_rung_token: true }
    if (L === 'stop-bypass-count') return cfg.stopBypass ?? { f_rows: 0, ledger: 'present' }
    if (L === 'qemu-tree-reset') return cfg.tree ?? { exit_code: 0, noop: true, restored: [], removed: [] }
    if (L === 'core-patch') return cfg.core ?? { exit_code: 0, output: 'ok' }
    if (L === 'detect-medium') return cfg.medium0 ?? { hci_kind: 'unknown', basis: 'none', confidence: 'none', reason: 'x', evidence: [], notes: [] }
    if ((m = /^detect-medium-(\d+)$/.exec(L))) return cfg.mediumLog ? cfg.mediumLog(Number(m[1])) : { hci_kind: 'unknown', basis: 'none', confidence: 'none' }
    if (L === 'build') return cfg.build ?? { build_ok: true, build_warnings: [] }
    if (/^rebuild-/.test(L)) return cfg.rebuild ?? { build_ok: true, build_warnings: [] }
    if ((m = /^run-(\d+)$/.exec(L))) return cfg.obs(Number(m[1]))
    if (/^derived-peek-/.test(L)) return { total: 0, new: 0, stop_points: [] }
    if (/^derived-\d+/.test(L)) return { total: 1, new: cfg.newRows ?? 1, stop_points: [] }
    if (L.startsWith('supervisor-')) return (cfg.supervisor && cfg.supervisor(Number(L.split('-')[1]))) ?? { route: 'fault-classifier' }
    if (L.startsWith('classify-')) return (cfg.classify && cfg.classify(Number(L.split('-')[1]))) ?? { category: 'unknown', fixer_ranking: [{ fixer: 'fixer-bootflow', rank: 1 }] }
    if (/^escalate-/.test(L)) return { new_facts_count: 0 }
    if ((m = /^memdump-plan-(\d+)$/.exec(L))) return typeof cfg.plan === 'function' ? cfg.plan(Number(m[1])) : (cfg.plan ?? { present: false, derived: false, plan: null, reason: 'no ring named' })
    if (/^general-\d+$/.test(L)) return cfg.general ?? { fixer: 'fixer-general', no_new_change: false, change_key: 'g' + call.n, mechanism: 'm', changes: [], build_ok: true, rationale: 'r', one_line_progress: 'p' }
    if (/^fixer-[a-z]+-\d+$/.test(L)) return cfg.fixer ?? { fixer: call.agentType, change: { description: 'd' }, change_key: 'k' + call.n, rationale: 'r', one_line_progress: 'p' }
    if (/^apply-/.test(L)) return { gate_pass: true, sync_ok: true, build_ok: true }
    if (L === 'verify-prep') return { ok: true }
    if (L === 'verify-stage1') return cfg.stage1 ?? { verdict: 'VERIFIED', verdict_label: 'VERIFIED (출처 검증 통과)', gates_passed: 3, gates_total: 3, verify_bypass: { count: 0, status: 'none', unproven: true } }
    if (L === 'verify-negative-round') return cfg.neg ?? { performed: true, run_exit: 124, console_bytes: 321 }
    if (L === 'verify-stage1-final') return cfg.stage1final ?? cfg.stage1 ?? { verdict: 'VERIFIED', gates_passed: 3, gates_total: 3, verify_bypass: { count: 0, unproven: false } }
    if (L === 'verify') return cfg.verifier ?? { script_passes: 3, final_passes: 3, final_verdict: 'VERIFIED', verify_bypass: null }
    if (L === 'analyze-run') return { rounds: 4, stall_stretches: 0, findings: 0 }
    return OK
  }
}

const BASE_ARGS = { workdir: '/wd', model: 'SM-X', bootloader_path: '/fw/pre.img', target: 'F2',
  soc_family: 'mediatek', arch: 'arm32', plugin_dir: '/plug', runtime_round_cap: 12 }
const prompts = (r, pred) => r.calls.filter(pred)
const delegated = r => r.calls.filter(c => !c.isShell)
const byLabel = (r, re) => r.calls.filter(c => re.test(c.label))

async function block(name, f) {
  try { await f() } catch (e) { check(name + ': the scenario ran to its end', false, e && e.stack) }
}

async function main() {
  // ---------------------------------------------------------------- A: MediaTek F2, autoboot
  await block('A', async () => {
    const rounds = {
      1: mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'], kernel_uniq: null }),
      2: mkObs({ milestone: 'lk_entry', milestones_reached: ['preloader_entry', 'lk_entry'], kernel_uniq: null }),
      3: mkObs({ milestone: 'kernel_entry',
        milestones_reached: ['preloader_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry'],
        rx_reported: true, rx_served: 3, rx_polls: 5 }),
      4: mkObs({ milestone: 'kernel_alive',
        milestones_reached: ['preloader_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'],
        channels: { uart_bytes: 10, kernel_lines: 400, host_lines: 4 }, kernel_uniq: 380, kernel_last_time: 12.5,
        kernel_alive_evidence: { channel: 'memdump', token: 'Freeing unused kernel memory', kernel_time: 12.5, task: 'swapper', via: 'alternate', note: '배너 미관측' } }),
    }
    const stage1 = { verdict: 'VERIFIED', verdict_label: 'x', gates_passed: 3, gates_total: 3, verify_bypass: { count: 2, status: 'present', unproven: true } }
    const stage1final = { verdict: 'VERIFIED', verdict_label: 'VERIFIED (출처 검증 통과) · 검증 우회 3건 · verify_ok: reached_bypassed', gates_passed: 3, gates_total: 3, verify_bypass: { count: 3, status: 'present', unproven: false } }
    const planOn = { present: true, derived: true, plan: { region_base: '0x1', region_size: 4096, console_size: 1024, source: 'lk_log', evidence: 'e' } }
    const plan = n => n >= 3 ? planOn : { present: false, derived: false, plan: null, reason: 'no ring named yet' }
    const r = await run(fn, BASE_ARGS, responder({ obs: n => rounds[n], stage1, stage1final, plan,
      medium0: { hci_kind: 'emmc', basis: 'dtb', confidence: 'medium', reason: 'r', evidence: ['e1'], notes: [] },
      mediumLog: () => ({ hci_kind: 'emmc', basis: 'bootloader_log', confidence: 'high', evidence: ['l1'] }) }))
    check('A: pipeline ran without throwing', !r.error, r.error && r.error.stack)
    const res = r.result || {}
    check('A: ladder has no surface rung (none dropped)', JSON.stringify(res.goals) === JSON.stringify(
      ['preloader_entry', 'bl31_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive']), JSON.stringify(res.goals))
    check('A: bl_surface none is not BLOCKED_NO_INPUT_PATH', res.stop_reason !== 'BLOCKED_NO_INPUT_PATH', res.stop_reason)
    check('A: bl31_entry (never observed) is not in reached_goals', Array.isArray(res.reached_goals) && !res.reached_goals.includes('bl31_entry'), JSON.stringify(res.reached_goals))
    check('A: bl31_entry is listed as passed over', (res.passed_over || []).includes('bl31_entry'), JSON.stringify(res.passed_over))
    check('A: reached_goals = the observed rungs only', JSON.stringify(res.reached_goals) === JSON.stringify(
      ['preloader_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive']), JSON.stringify(res.reached_goals))
    check('A: rung_states.bl31_entry not_reached', res.rung_states?.bl31_entry === 'not_reached', JSON.stringify(res.rung_states))
    check('A: rung_states.verify_ok reached_bypassed (count 3)', res.rung_states?.verify_ok === 'reached_bypassed', JSON.stringify(res.rung_states))
    check('A: rung_states.kernel_alive reached', res.rung_states?.kernel_alive === 'reached', JSON.stringify(res.rung_states))
    check('A: grade text says verify_ok bypass count', res.grade === 'F2 (verify_ok 우회 3건)', res.grade)
    check('A: verify_bypass count + unproven in result', res.verify_bypass?.count === 3 && res.verify_bypass?.unproven === false, JSON.stringify(res.verify_bypass))
    check('A: autoboot observed after kernel_entry', res.autoboot === 'observed', res.autoboot)
    check('A: negative test performed and reported', res.negative_test?.performed === true, JSON.stringify(res.negative_test))
    check('A: success true (VERIFIED)', res.success === true, JSON.stringify(res.verdict))
    // family kit injection: every delegated prompt a family agent reads
    const famTypes = ['static-analyzer', 'supervisor', 'fault-classifier']
    const sites = delegated(r).filter(c => famTypes.includes(c.agentType) || /^fixer-/.test(c.agentType || '') || c.label === 'build' || /^rebuild-/.test(c.label) || /^general-/.test(c.label))
    const missing = sites.filter(c => !(has(c.prompt, FAM_LINE + '\n') && has(c.prompt, RB_LINE + '\n')))
    check('A: every family-agent prompt carries both family lines (' + sites.length + ' prompts)', sites.length >= 5 && missing.length === 0, missing.map(c => c.label).join(','))
    // ordering of the build preparation
    const order = r.calls.map(c => c.label)
    const iTree = order.indexOf('qemu-tree-reset'), iCore = order.indexOf('core-patch'), iMed = order.indexOf('detect-medium'), iBuild = order.indexOf('build')
    check('A: qemu_tree reset -> core patch -> detect_medium -> build', iTree >= 0 && iTree < iCore && iCore < iMed && iMed < iBuild, order.slice(0, 30).join(' '))
    check('A: reset command is qemu_tree.sh reset', has(r.calls[iTree].prompt, 'scripts/qemu_tree.sh" reset'), r.calls[iTree].prompt)
    check('A: core patch passes --family mediatek', has(r.calls[iCore].prompt, 'patch_qemu_core.py --family mediatek'), r.calls[iCore].prompt)
    const build = r.calls[iBuild]
    check('A: build prompt points at the mixed-arch template + example + runbook', has(build.prompt, 'templates/machine_mixed_arch.c.tmpl') && has(build.prompt, 'examples/a136u-mt6833') && has(build.prompt, RB_LINE), '')
    check('A: build prompt has no "no AArch32 template" instruction', !has(build.prompt, 'no AArch32 template yet') && !has(build.prompt, 'machine template is missing'), '')
    check('A: build prompt says derive only, never borrow', has(build.prompt, 'ONLY from those') && has(build.prompt, 'not borrowable'), '')
    check('A: build prompt: medium follows kind (emmc, no storage_hci)', has(build.prompt, 'build_lu.py "/wd" --out /wd/fw/lu0.img --medium emmc') && has(build.prompt, 'do NOT use storage_hci.c.tmpl'), build.prompt.slice(build.prompt.indexOf('3. Synthesise'), build.prompt.indexOf('3. Synthesise') + 300))
    check('A: build prompt records touched tree files', has(build.prompt, 'qemu_tree.sh" record hw/arm/meson.build'), '')
    check('A: build prompt origin-aware placement', has(build.prompt, 'origin "medium": the machine does NOT place it') && has(build.prompt, 'origin "handoff"'), '')
    check('A: patch_kernel call has 3 args incl. sites file', has(build.prompt, 'patch_kernel.py /wd/fw/Image /wd/fw/Image.patched /wd/kernel_patch_sites.json'), '')
    check('A: patch_qemu_core no longer in the build agent step list', !has(build.prompt, 'patch_qemu_core.py  (idempotent'), '')
    // memdump derive happened and was recorded
    const planCall = byLabel(r, /^memdump-plan-/)
    check('A: memdump derive attempted with host-line filter', planCall.length >= 1 && has(planCall[0].prompt, 'memdump_observe.py derive') && has(planCall[0].prompt, 'qemu-system-'), planCall[0] && planCall[0].prompt)
    check('A: memdump evidence handed to static-analyzer to record in STATIC.md', byLabel(r, /^memdump-evidence-/).length === 1, '')
    // kernel metrics recorded only when the channel exists
    const goal4 = byLabel(r, /^goal-4$/)[0], goal1 = byLabel(r, /^goal-1$/)[0]
    check('A: round with kernel channel records fp_klast/fp_kuniq', goal4 && has(goal4.prompt, 'fp_klast=12.5') && has(goal4.prompt, 'fp_kuniq=380'), goal4 && goal4.prompt)
    check('A: round without kernel channel keeps its old identity (no fp_k*)', goal1 && !has(goal1.prompt, 'fp_klast') && !has(goal1.prompt, 'fp_kuniq'), goal1 && goal1.prompt)
    check('A: kernel_alive banner-not-observed is recorded', has(goal4.prompt, '배너 미관측'), goal4 && goal4.prompt)
    // medium decision recorded in STATIC.md
    check('A: medium detection recorded in STATIC.md (printf >> STATIC.md)', byLabel(r, /^record-medium/).every(c => has(c.prompt, '>> "/wd/STATIC.md"')) && byLabel(r, /^record-medium/).length >= 1, '')
    // verify wiring
    const v1 = byLabel(r, /^verify-stage1$/)[0], vneg = byLabel(r, /^verify-negative-round$/)[0], v2 = byLabel(r, /^verify-stage1-final$/)[0], vr = byLabel(r, /^verify$/)[0]
    check('A: verify.py gets --round --trace --stage-map --bypass-ledger --memdump-log', v1 && ['--round 4', '--trace "$TRACE"', '--stage-map "$WD/stage_map.json"', '--bypass-ledger "$WD/06_machine/bypasses.md"', '--memdump-log', '--negative-console', '--verify-ok-token', '--shape-budget 120'].every(t => has(v1.prompt, t)), v1 && v1.prompt)
    check('A: verify trace comes from the observation of the last round', v1 && has(v1.prompt, "TRACE='/trace/run.log'"), v1 && v1.prompt)
    check('A: surface none -> no --surface / --input-token passed', v1 && !has(v1.prompt, '--surface') && !has(v1.prompt, '--input-token'), v1 && v1.prompt)
    check('A: no ~/rehost/_traces lookup in the verify command', v1 && !has(v1.prompt, '_traces'), '')
    check('A: negative round after stage 1, before the final stage 1 and the verifier', v1 && vneg && v2 && vr && v1.n < vneg.n && vneg.n < v2.n && v2.n < vr.n, [v1 && v1.n, vneg && vneg.n, v2 && v2.n, vr && vr.n].join(','))
    check('A: negative round makes the image, saves avb_negative.txt (not console_N)', vneg && has(vneg.prompt, 'make_negative_image.py') && has(vneg.prompt, 'avb_negative.txt') && has(vneg.prompt, 'fw/lu0_negative.img') && has(vneg.prompt, 'MEDIUM='), vneg && vneg.prompt)
    check('A: negative round never overwrites fw/lu0.img', vneg && !has(vneg.prompt, '--out "$WD/fw/lu0.img"') && !/>\s*"?\$WD\/fw\/lu0\.img/.test(vneg.prompt), '')
    check('A: negative round number cannot collide with a real round', vneg && has(vneg.prompt, 'N=9004'), vneg && vneg.prompt.slice(0, 200))
    check('A: stale avb_negative.txt cleared before measuring', byLabel(r, /^verify-clear-negative$/).length === 1 && byLabel(r, /^verify-clear-negative$/)[0].n < v1.n, '')
    check('A: verifier is told the count goes in the first lines of VERIFICATION.md', vr && has(vr.prompt, 'FIRST lines') && has(vr.prompt, 'verify_bypass'), '')
    const pk = byLabel(r, /^package$/)[0]
    check('A: package prompt carries the grade text and the negative-test cost', pk && has(pk.prompt, 'F2 (verify_ok 우회 3건)') && has(pk.prompt, 'negative test ran one extra round'), pk && pk.prompt.slice(0, 600))
    check('A: package excludes the negative medium copy', pk && has(pk.prompt, 'NOT fw/lu0_negative.img'), '')
    check('A: grade text logged', r.logs.some(l => has(l, 'F2 (verify_ok 우회 3건)')), r.logs.join('\n'))
    check('A: .sboot_version marker command is the first call', r.calls[0].label === 'workspace-marker' && has(r.calls[0].prompt, '.sboot_version') && has(r.calls[0].prompt, '.claude-plugin/plugin.json'), r.calls[0].prompt)
    check('A: marker never overwrites and skips a resumed workspace', has(r.calls[0].prompt, 'if [ -e "$WS/.sboot_version" ]') && has(r.calls[0].prompt, 'rounds.jsonl'), '')
    check('A: carve/stage_map get --arch in the prior prompt', (() => { const p = byLabel(r, /^analyze$/)[0]; return has(p.prompt, 'pass --arch arm32 to EVERY carve_disasm.py call') && has(p.prompt, '--arch arm32 --profile mediatek --origin container'); })(), '')
    check('A: prior prompt has the channel column + banner-first kernel_alive + hardware-SHA branch', (() => { const p = byLabel(r, /^analyze$/)[0].prompt; return has(p, '<milestone>\\t<token>[\\t<channel>]') && has(p, 'banner\n') !== undefined && has(p, 'HARDWARE') && has(p, 'reached_bypassed') && has(p, 'MEMORY-DUMP CHANNEL'); })(), '')
    check('A: prior prompt no longer calls a surface of none a hard blocker', !has(byLabel(r, /^analyze$/)[0].prompt, '"none" is a hard\n'), '')
    check('A: prior prompt no longer says the images verify unpatched unconditionally', !has(byLabel(r, /^analyze$/)[0].prompt, 'The images are genuinely signed, so verification is expected to\n   PASS unpatched'), '')
    const sup1 = byLabel(r, /^supervisor-1$/)[0], sup4 = byLabel(r, /^supervisor-4$/)[0]
    check('A: before the memory-dump plan the supervisor is told the run sees the UART only', sup1 && has(sup1.prompt, 'Observation channels: UART only') && has(sup1.prompt, 'not evidence about it'), sup1 && sup1.prompt.slice(0, 80))
    check('A: after the plan was derived the channel is reported on', sup4 && has(sup4.prompt, 'Observation channels: UART + memory dump'), sup4 && sup4.prompt.slice(0, 80))
    check('A: the rung -> stage mapping is written for the run script (stage-rungs step)', byLabel(r, /^stage-rungs$/).length === 1 && has(byLabel(r, /^stage-rungs$/)[0].prompt, 'stage_rungs.json'), '')
    check('A: record-blocker not called for none', byLabel(r, /^record-blocker$/).length === 0, '')
  })

  // ---------------------------------------------------------------- B: BLOCKED_ARCH semantics
  await block('B', async () => {
    const r1 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, arch_supported: false, stages: [] } }))
    check('B: arch_supported=false -> BLOCKED_ARCH', r1.result?.stop_reason === 'BLOCKED_ARCH', JSON.stringify(r1.result))
    check('B: BLOCKED_ARCH names the missing entry signature and keeps "tool gap" wording', has(r1.result?.detail, '진입 시그니처') && has(r1.result?.detail, '펌웨어의 한계가 아니라 도구의 결손'), r1.result?.detail)
    check('B: BLOCKED_ARCH does not claim the signature is "not defined yet"', !has(r1.result?.detail, '아직 정의되지 않았습니다'), r1.result?.detail)
    check('B: BLOCKED_ARCH stops before any build', !r1.calls.some(c => c.label === 'build' || c.label === 'qemu-tree-reset'), '')
    // arm32 alone is not a stop
    const r2 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }), prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [MT_STAGES[0]] }, supervisor: () => ({ route: 'fault-classifier' }) }))
    check('B: arch=arm32 with a derived map is not a stop at analysis', r2.calls.some(c => c.label === 'build'), r2.calls.map(c => c.label).slice(0, 15).join(' '))
    // unconfirmed-only map -> one re-derivation, then proceeds with the confirmed result
    const calls = []
    const r3 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }),
      prior: { ...MT_PRIOR, stages: [{ name: 'preloader', arch: 'aarch32', origin: 'container', state: 'unconfirmed' }] },
      override: async c => { if (c.label === 'analyze-rederive') return { arch_supported: true, new_facts_count: 1, stages: [MT_STAGES[0]] } } }))
    const redo = byLabel(r3, /^analyze-rederive$/)
    check('B: unconfirmed-only map triggers one re-derivation with the candidates', redo.length === 1 && has(redo[0].prompt, 'base.rejected_anchors') && has(redo[0].prompt, 'Family knowledge:'), redo[0] && redo[0].prompt)
    check('B: after re-derivation the exec stage builds the ladder', JSON.stringify(r3.result?.goals?.slice(0, 1)) === JSON.stringify(['preloader_entry']), JSON.stringify(r3.result?.goals))
    check('B: an unconfirmed stage is not documented as a bypass', !r3.logs.some(l => has(l, '각각 우회로 문서화')), r3.logs.join('\n'))
    // a stage that is still unconfirmed after the re-derivation: honest, no BLOCKED_ARCH
    const r4 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [{ name: 'preloader', state: 'unconfirmed' }] },
      build: { build_ok: false, build_error: 'entry undetermined' },
      override: async c => { if (c.label === 'analyze-rederive') return { arch_supported: true, new_facts_count: 0, stages: [{ name: 'preloader', state: 'unconfirmed' }] } } }))
    check('B: still unconfirmed -> no BLOCKED_ARCH, Build reports (BLOCKED_BUILD)', r4.result?.stop_reason === 'BLOCKED_BUILD', JSON.stringify(r4.result))
    // a stage named kernel gets no rung of its own
    const r5 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0], { name: 'kernel', arch: 'aarch64', origin: 'handoff', state: 'exec' }] } }))
    check('B: a "kernel" stage does not duplicate kernel_entry', (r5.result?.goals || r5.calls.map(c => c.prompt).join('')).length > 0 && r5.logs.some(l => has(l, '칸을 만들지 않은 스테이지')), r5.logs.join('\n'))
  })

  // ---------------------------------------------------------------- C: exynos path unchanged in kind
  await block('C', async () => {
    const r = await run(fn, { ...BASE_ARGS, soc_family: 'exynos', arch: 'arm64', bl_surface: 'shell', target: 'F1' },
      responder({ family: 'exynos', obs: n => mkObs({ milestone: n === 1 ? 'preloader_entry' : 'shell', milestones_reached: n === 1 ? ['preloader_entry'] : ['preloader_entry', 'shell'] }), prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [A64_STAGE] } }))
    check('C: exynos F1 ladder keeps its surface rung', JSON.stringify(r.result?.goals) === JSON.stringify(['preloader_entry', 'shell']), JSON.stringify(r.result?.goals))
    const core = byLabel(r, /^core-patch$/)[0]
    check('C: exynos gets the SMC-hook patch set', core && has(core.prompt, 'patch_qemu_core.py --family exynos'), core && core.prompt)
    const cls = r.calls.filter(c => c.agentType === 'static-analyzer')[0]
    check('C: family with no profile lists reads (none)', has(cls.prompt, 'Family knowledge: (none)') && has(cls.prompt, 'Runbook: (none)'), cls.prompt.slice(0, 500))
    const build = byLabel(r, /^build$/)[0]
    check('C: aarch64 chain builds from machine_full + storage_hci (medium unknown)', has(build.prompt, '/plug/templates/machine_full.c.tmpl plus /plug/templates/storage_hci.c.tmpl') && !has(build.prompt, 'machine_mixed_arch.c.tmpl" ') , '')
    check('C: F1 build does not call patch_kernel', !has(build.prompt, 'patch_kernel.py'), '')
    check('C: F1 never runs a negative test or a memdump derive', !r.calls.some(c => /^verify-negative-round|^memdump-plan-/.test(c.label)), '')
    check('C: F1 result carries no verify_ok state', r.result && r.result.grade === 'F1', r.result && r.result.grade)
  })

  await block('C2', async () => {
    const r = await run(fn, { ...BASE_ARGS, soc_family: 'generic', target: 'F1' }, responder({ family: 'generic', obs: () => mkObs({ milestones_reached: ['preloader_entry'] }), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    const core = byLabel(r, /^core-patch$/)[0]
    check('C: another family with an AArch32 stage gets the SMC-hook set AND the AArch32 patch (--family all)', core && has(core.prompt, 'patch_qemu_core.py --family all'), core && core.prompt)
    const rm = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: () => mkObs({ milestones_reached: ['preloader_entry'] }), prior: { ...MT_PRIOR, stages: [A64_STAGE] }, family: 'mediatek' }))
    check('C: the MediaTek family keeps its own set', has(byLabel(rm, /^core-patch$/)[0].prompt, 'patch_qemu_core.py --family mediatek'), '')
  })

  // ---------------------------------------------------------------- D: family kit failures never stop the run
  await block('D', async () => {
    const r = await run(fn, BASE_ARGS, responder({ kit: { family: 'mediatek', knowledge: [], runbook: '', error: 'unreadable', profile: '' },
      obs: n => mkObs({ milestone: 'x' }), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('D: unreadable profile is warned, not fatal', r.logs.some(l => has(l, '프로필을 읽지 못했습니다')) && r.calls.some(c => c.label === 'build'), r.logs.slice(0, 8).join('\n'))
    const p = byLabel(r, /^analyze$/)[0]
    check('D: prompts say (none) when the kit could not be read', has(p.prompt, 'Family knowledge: (none)'), '')
    const r2 = await run(fn, BASE_ARGS, responder({ kit: null, obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('D: no kit answer at all is warned, not fatal', r2.logs.some(l => has(l, 'family_kit.py 의 결과를 얻지 못했습니다')) && r2.calls.some(c => c.label === 'build'), '')
    const r3 = await run(fn, BASE_ARGS, responder({ kit: { family: 'mediatek', knowledge: ['knowledge/family_a.md', 'knowledge/nope.md'], runbook: 'knowledge/gone.md', missing: ['knowledge/nope.md', 'knowledge/gone.md'], note: 'n' },
      obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    const p3 = byLabel(r3, /^analyze$/)[0]
    check('D: files the plugin does not have are dropped from the lists', has(p3.prompt, 'Family knowledge: /plug/knowledge/family_a.md\n') && has(p3.prompt, 'Runbook: (none)'), p3.prompt.slice(p3.prompt.indexOf('Family knowledge'), p3.prompt.indexOf('Family knowledge') + 200))
    check('D: a decision is journaled for the family kit', byLabel(r3, /^family-decision$/).length === 1 && has(byLabel(r3, /^family-decision$/)[0].prompt, 'decision'), '')
  })

  // ---------------------------------------------------------------- E: qemu tree cannot be proven clean
  await block('E', async () => {
    const r = await run(fn, BASE_ARGS, responder({ obs: () => mkObs(), tree: { exit_code: 2, error: 'pristine tarball 이 없어 복원할 수 없습니다' } }))
    check('E: tree reset exit 2 -> BLOCKED_ENV', r.result?.stop_reason === 'BLOCKED_ENV', JSON.stringify(r.result))
    check('E: the stderr sentence and /sboot-rehost:init are reported', r.logs.some(l => has(l, 'pristine tarball')) && r.logs.some(l => has(l, '/sboot-rehost:init')), r.logs.join('\n'))
    check('E: nothing is patched or built on an unproven tree', !r.calls.some(c => c.label === 'core-patch' || c.label === 'build'), r.calls.map(c => c.label).join(' '))
    const r2 = await run(fn, BASE_ARGS, responder({ obs: () => mkObs(), core: { exit_code: 1, output: '[FAIL] anchor count 0' } }))
    check('E: core patch failure -> BLOCKED_BUILD, no machine build', r2.result?.stop_reason === 'BLOCKED_BUILD' && !r2.calls.some(c => c.label === 'build'), JSON.stringify(r2.result))
  })

  // ---------------------------------------------------------------- F: round numbering after qemu_abort
  await block('F', async () => {
    const seq = []
    const r = await run(fn, { ...BASE_ARGS, target: 'F1', prior: undefined, bl_surface: 'shell' }, responder({
      prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [MT_STAGES[0]] },
      obs: n => { seq.push(n); return n === 1 ? mkObs({ run_fault: true, run_fault_line: 'assert x' }) : mkObs({ milestone: 'shell', milestones_reached: ['preloader_entry', 'shell'] }) } }))
    const runs = r.calls.filter(c => /^run-\d+$/.test(c.label)).map(c => c.label)
    check('F: round after a qemu_abort is run-2, not run-3', JSON.stringify(runs) === JSON.stringify(['run-1', 'run-2']), runs.join(','))
    check('F: the abort round is still answered by the general fixer', r.calls.some(c => c.label === 'general-1'), '')
  })

  // ---------------------------------------------------------------- G: observed waiting for input
  await block('G', async () => {
    const wait = n => mkObs({ rx_reported: true, rx_polls: 50000, rx_served: 3, exceptions: 0, stall_count: n })
    const r = await run(fn, BASE_ARGS, responder({ obs: wait, prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('G: surface none + parked on the console for 2 rounds -> BLOCKED_NO_INPUT_PATH', r.result?.stop_reason === 'BLOCKED_NO_INPUT_PATH', JSON.stringify(r.result && { s: r.result.stop_reason, d: r.result.detail }))
    check('G: it takes the observation, not the derivation (needs INPUT_WAIT_ROUNDS rounds)', r.calls.filter(c => /^run-\d+$/.test(c.label)).length === 2, r.calls.filter(c => /^run-/.test(c.label)).length)
    check('G: the stop is recorded as a blocker', r.calls.some(c => /^record-input-blocker/.test(c.label) && has(c.prompt, 'BLOCKED_NO_INPUT_PATH')), '')
    // a handful of polls is a key check, not a wait
    let n3 = 0
    const r2 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 4 }, responder({ obs: () => mkObs({ rx_reported: true, rx_polls: 7, exceptions: 0 }), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('G: a few polls never stop the run', r2.result?.stop_reason !== 'BLOCKED_NO_INPUT_PATH', JSON.stringify(r2.result && r2.result.stop_reason))
    // exceptions mean some other stop point
    const r3 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 4 }, responder({ obs: () => mkObs({ rx_reported: true, rx_polls: 90000, exceptions: 40, origin_type: 'data_abort' }), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('G: a stall with exceptions is not "waiting for input"', r3.result?.stop_reason !== 'BLOCKED_NO_INPUT_PATH', JSON.stringify(r3.result && r3.result.stop_reason))
    // a surface that exists is never this stop
    const r4 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 3 }, responder({ obs: wait, prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [MT_STAGES[0]] } }))
    check('G: with a shell surface the wait rule does not apply', r4.result?.stop_reason !== 'BLOCKED_NO_INPUT_PATH', JSON.stringify(r4.result && r4.result.stop_reason))
    // the measured field wins when run_round reports one
    const r5 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 3 }, responder({ obs: () => mkObs({ waiting_for_input: false, rx_reported: true, rx_polls: 99999 }), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('G: waiting_for_input=false from run_round overrides the poll heuristic', r5.result?.stop_reason !== 'BLOCKED_NO_INPUT_PATH', JSON.stringify(r5.result && r5.result.stop_reason))
  })

  // ---------------------------------------------------------------- H: boot medium decided by the log
  await block('H', async () => {
    const rr = n => n === 1 ? mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] })
      : mkObs({ milestone: 'lk_entry', milestones_reached: ['preloader_entry', 'lk_entry'] })
    const r = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: rr, prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] },
      medium0: { hci_kind: 'unknown', basis: 'none', confidence: 'none', evidence: [], notes: ['no dtb'] },
      mediumLog: n => ({ hci_kind: 'emmc', basis: 'bootloader_log', confidence: 'high', evidence: ['[SD0] x'] }) }))
    const det = byLabel(r, /^detect-medium-1$/)[0]
    check('H: round 1 asks detect_medium with that round\'s console, host lines removed', det && has(det.prompt, '/wd/07_logs/console_1.txt') && has(det.prompt, 'grep -a -v -E') && has(det.prompt, '--bootloader-log'), det && det.prompt)
    const rb = byLabel(r, /^rebuild-1$/)[0]
    check('H: unknown -> emmc from the log is a build-layer change: machine and medium rebuilt', rb && has(rb.prompt, 'REBUILD') && has(rb.prompt, '--medium emmc') && has(rb.prompt, 'not the UFS host controller'), rb && rb.prompt.slice(0, 500))
    check('H: the rebuild is recorded as build_layer with change_key medium:unknown->emmc', r.calls.some(c => /^medium-rebuild-record-1$/.test(c.label) && has(c.prompt, 'medium:unknown->emmc') && has(c.prompt, 'build_layer')), '')
    check('H: no second detection once the log decided', byLabel(r, /^detect-medium-/).filter(c => c.label !== 'detect-medium').length === 1, byLabel(r, /^detect-medium-/).map(c => c.label).join(','))
    const rbCount = byLabel(r, /^rebuild-/).length
    check('H: rebuilt exactly once', rbCount === 1, rbCount)
    // same answer as the DTB: no rebuild
    const r2 = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: rr, prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] },
      medium0: { hci_kind: 'emmc', basis: 'dtb', confidence: 'medium', evidence: [], notes: [] },
      mediumLog: () => ({ hci_kind: 'emmc', basis: 'bootloader_log', confidence: 'high', evidence: ['l'] }) }))
    check('H: dtb and log agree -> no rebuild', byLabel(r2, /^rebuild-/).length === 0, '')
    // dtb said ufs, the log says emmc
    const r3 = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: rr, prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] },
      medium0: { hci_kind: 'ufs', basis: 'dtb', confidence: 'low', evidence: [], notes: [] },
      mediumLog: () => ({ hci_kind: 'emmc', basis: 'bootloader_log', confidence: 'high', evidence: ['l'] }) }))
    check('H: dtb ufs vs log emmc -> rebuild for emmc', byLabel(r3, /^rebuild-/).length === 1 && has(byLabel(r3, /^rebuild-/)[0].prompt, 'ufs → emmc') === false || byLabel(r3, /^rebuild-/).length === 1, '')
    // an answer that is only "unknown" never overwrites a DTB answer
    const r4 = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: rr, prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] },
      medium0: { hci_kind: 'emmc', basis: 'dtb', confidence: 'medium', evidence: [], notes: [] },
      mediumLog: () => ({ hci_kind: 'unknown', basis: 'none', confidence: 'none', evidence: [] }) }))
    check('H: a log that decides nothing leaves the DTB answer and rebuilds nothing', byLabel(r4, /^rebuild-/).length === 0, '')
    const b0 = byLabel(r4, /^build$/)[0]
    check('H: build with a DTB-decided medium passes --medium', has(b0.prompt, '--medium emmc'), '')
    const rU = await run(fn, { ...BASE_ARGS, target: 'F1' }, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] } }))
    check('H: an undecided medium passes no --medium and says so', !has(byLabel(rU, /^build$/)[0].prompt, '--medium ') && has(byLabel(rU, /^build$/)[0].prompt, '미확정'), '')
  })

  // ---------------------------------------------------------------- I: guest reset hypothesis
  await block('I', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'none', guest_reset_signal: true, guest_reset: { host_line: 'x', after_s: 0.38 } }),
      supervisor: () => ({ route: 'fault-classifier' }),
      classify: () => ({ category: 'guest_reset_after_jump', fixer_ranking: [] }) }))
    const cls = byLabel(r, /^classify-1$/)[0]
    check('I: guest_reset_signal reaches the classifier as a candidate', cls && has(cls.prompt, 'guest_reset_after_jump') && has(cls.prompt, 'HYPOTHESIS'), cls && cls.prompt)
    const esc = byLabel(r, /^escalate-1-reset$/)[0]
    check('I: the named hypothesis is DERIVED (escalation with a focus), not fixed', esc && has(esc.prompt, 'FOCUS:') && has(esc.prompt, 'Do NOT fix it'), esc && esc.prompt)
    check('I: no fixer was asked for a no-owner hypothesis', !r.calls.some(c => /^fixer-/.test(c.label)), r.calls.map(c => c.label).join(' '))
    // supervisor sends it straight to the general fixer: it is re-routed to the classifier
    const r2 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ guest_reset_signal: true }), supervisor: () => ({ route: 'fixer-general' }), classify: () => ({ category: 'guest_reset_after_jump', fixer_ranking: [] }) }))
    check('I: supervisor -> fixer-general with a reset signal is rerouted to the classifier', byLabel(r2, /^classify-1$/).length === 1 && !r2.calls.some(c => c.label === 'general-1' && true && c.n < byLabel(r2, /^classify-1$/)[0].n), r2.calls.map(c => c.label).join(' '))
    // kernel reached: the signal is no longer a stop-point signal
    const r3 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestones_reached: ['kernel_alive'], guest_reset_signal: true }) }))
    check('I: with kernel_alive reached the classifier is not pushed towards guest_reset', !r3.calls.some(c => /^classify-/.test(c.label) && has(c.prompt, 'guest_reset_signal is true and kernel_alive was NOT reached')), '')
  })

  // ---------------------------------------------------------------- J: negative test off / unproven
  await block('J', async () => {
    const rounds = { 1: mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }) }
    const r = await run(fn, { ...BASE_ARGS, target: 'F2', negative_test: false }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: n => mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'] }) }))
    check('J: negative_test=false runs no negative round', !r.calls.some(c => c.label === 'verify-negative-round'), '')
    check('J: unproven verification is reported, never "passed"', r.result?.verify_bypass?.unproven === true && r.result?.negative_test?.performed === false, JSON.stringify(r.result && [r.result.verify_bypass, r.result.negative_test]))
    check('J: no bypass -> plain grade', r.result?.grade === 'F2' && r.result?.rung_states?.verify_ok === 'reached', JSON.stringify(r.result && [r.result.grade, r.result.rung_states]))
    // UNVERIFIED -> no negative round
    const r2 = await run(fn, { ...BASE_ARGS, target: 'F2' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, stage1: { verdict: 'UNVERIFIED', gates_passed: 2, gates_total: 3, verify_bypass: { count: 0, unproven: true } },
      verifier: { script_passes: 2, final_passes: 2, final_verdict: 'UNVERIFIED' },
      obs: n => mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'] }) }))
    check('J: UNVERIFIED stage 1 -> no negative round', !r2.calls.some(c => c.label === 'verify-negative-round') && r2.result?.success === false, '')
    // the verifier may find a bypass the script did not
    const r3 = await run(fn, { ...BASE_ARGS, target: 'F2' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, neg: { performed: false, skipped_reason: 'no vbmeta' },
      verifier: { script_passes: 3, final_passes: 3, final_verdict: 'VERIFIED', verify_bypass: { count: 1, unproven: true } },
      obs: n => mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'] }) }))
    check('J: a bypass only the verifier found still counts (max of the two)', r3.result?.verify_bypass?.count === 1 && r3.result?.grade === 'F2 (verify_ok 우회 1건)', JSON.stringify(r3.result && [r3.result.verify_bypass, r3.result.grade]))
    check('J: make_negative_image failure is reported as not performed with its reason', has(r3.result?.negative_test?.reason, 'no vbmeta'), JSON.stringify(r3.result && r3.result.negative_test))
    check('J: only one verify.py run when the negative round did not happen', !r3.calls.some(c => c.label === 'verify-stage1-final'), '')
  })

  // ---------------------------------------------------------------- K: surfaces that exist keep their flags
  await block('K', async () => {
    const r = await run(fn, { ...BASE_ARGS, target: 'F2', soc_family: 'exynos', arch: 'arm64' }, responder({ family: 'exynos', prior: { ...MT_PRIOR, bl_surface: 'fastboot', stages: [MT_STAGES[0]] },
      obs: n => mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'fastboot', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'] }) }))
    const v1 = byLabel(r, /^verify-stage1$/)[0]
    check('K: fastboot surface passes --surface fastboot --input-token getvar:', v1 && has(v1.prompt, '--surface fastboot') && has(v1.prompt, "--input-token 'getvar:'"), v1 && v1.prompt)
    check('K: surface derivation corrected the hint to fastboot', JSON.stringify(r.result?.goals?.slice(0, 2)) === JSON.stringify(['preloader_entry', 'fastboot']), JSON.stringify(r.result?.goals))
  })

  // ---------------------------------------------------------------- L: hints and routing text
  await block('L', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'none', channels: { uart_bytes: 4, kernel_lines: 900, host_lines: 3 }, kernel_uniq: 800, kernel_last_time: 30, kernel_moving: true,
        kernel_alive_evidence: { channel: 'memdump', via: 'alternate', note: '배너 미관측' }, kernel: { gaps: { count: 2, total_s: 3.5, span_s: 60 } }, early_exit: { reason: 'exceptions' } }) }))
    const sup = byLabel(r, /^supervisor-1$/)[0]
    check('L: supervisor sees the kernel channel, the gaps and "banner not observed"', sup && has(sup.prompt, 'kernel_lines=900') && has(sup.prompt, 'kernel log gaps: 2') && has(sup.prompt, 'banner itself was NOT observed') && has(sup.prompt, 'kernel log is moving'), sup && sup.prompt)
    check('L: kernel log gaps are logged as suspected loss', r.logs.some(l => has(l, '커널 로그 유실 의심 2 구간')), r.logs.join('\n'))
    check('L: fingerprint text carries kernel depth', has(sup.prompt, '"kernel_uniq":800'), '')
    check('L: supervisor knows the surface is none and autoboot pending', has(sup.prompt, 'Surface: none') && has(sup.prompt, 'autoboot is pending'), '')
    const r2 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1, max_exceptions: 1000000 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    check('L: max_exceptions is passed to the run only when set', has(byLabel(r2, /^run-1$/)[0].prompt, 'MAX_EXCEPTIONS=1000000 TIMEOUT=200 ') && !has(byLabel(r, /^run-1$/)[0].prompt, 'MAX_EXCEPTIONS'), '')
  })

  // ---------------------------------------------------------------- M: every delegation site
  await block('M', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 2 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'none', escalate_to_analyst: true }),
      supervisor: n => ({ route: n === 1 ? 'static-analyzer' : 'fault-classifier', prescribed_fixer: 'fixer-memory' }),
      classify: () => ({ category: 'mmc_partition_scan_failed', fixer_ranking: [{ fixer: 'fixer-storage', rank: 1 }, { fixer: 'fixer-kernel', rank: 2 }] }),
      fixer: { fixer: 'x', not_mine: true, no_new_change: false },
      plan: { present: true, derived: true, plan: { region_base: '0x2', region_size: 8192, console_size: 2048 } } }))
    const need = c => has(c.prompt, FAM_LINE + '\n') && has(c.prompt, RB_LINE + '\n')
    const kinds = {
      'static-analyzer prior': byLabel(r, /^analyze$/)[0],
      'escalation': byLabel(r, /^escalate-1$/)[0],
      'memdump evidence': byLabel(r, /^memdump-evidence-/)[0],
      'supervisor': byLabel(r, /^supervisor-1$/)[0],
      'fault-classifier': byLabel(r, /^classify-1$/)[0],
      'specialist fixer': byLabel(r, /^fixer-storage-1$/)[0],
      'general fixer': byLabel(r, /^general-1$/)[0],
      'build': byLabel(r, /^build$/)[0],
    }
    for (const [k, c] of Object.entries(kinds)) check('M: ' + k + ' prompt exists and carries the family kit', !!c && need(c), c ? c.prompt.slice(0, 200) : 'no such call')
    const cls = kinds['fault-classifier']
    check('M: classifier Knowledge tables = common three + the family table', cls && has(cls.prompt, 'Knowledge tables: ' + COMMON.concat(KIT.knowledge).map(plugAbs).join(', ') + '.'), cls && cls.prompt.slice(cls.prompt.indexOf('Knowledge tables'), cls.prompt.indexOf('Knowledge tables') + 220))
    check('M: classifier prompt is no longer the broken "Do not match against the a class" sentence', cls && !has(cls.prompt, 'against the\na class') && !has(cls.prompt, 'against the a class'), '')
    const allDelegated = delegated(r).filter(c => c.agentType !== 'verifier' && c.label !== 'package')
    const lacking = allDelegated.filter(c => !need(c))
    check('M: no delegated prompt (except verifier/package) lacks the family kit (' + allDelegated.length + ' checked)', allDelegated.length >= 8 && lacking.length === 0, lacking.map(c => c.label).join(','))
    check('M: the supervisor prescription and ranking were all asked before the general fixer', ['fixer-memory-1', 'fixer-storage-1', 'fixer-kernel-1'].every(l => r.calls.some(c => c.label === l)) && r.calls.findIndex(c => c.label === 'general-1') > r.calls.findIndex(c => c.label === 'fixer-kernel-1'), r.calls.map(c => c.label).join(' '))
    // the exact set of delegation sites is a closed list
    const labelsOf = new Set(delegated(r).map(c => c.label.replace(/-\d+(-reset)?$/, '')))
    const known = ['analyze', 'build', 'escalate', 'supervisor', 'classify', 'fixer-memory', 'fixer-storage', 'fixer-kernel', 'general', 'memdump-evidence', 'verify', 'package', 'analyze-rederive', 'analyze-tokens', 'rebuild']
    check('M: no delegation site this list does not know about', [...labelsOf].every(l => known.includes(l)), [...labelsOf].join(','))
  })

  // ---------------------------------------------------------------- X: the emitted commands, executed
  await block('X', async () => {
    // every shell command the pipeline emitted in the big MediaTek run parses as bash
    const wd = mktmp('ws'), plug = fakePlugin({})
    const rounds = {
      1: mkObs({ milestone: 'kernel_entry', milestones_reached: ['preloader_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry'], trace: '/tr ace/run 4.log' }),
      2: mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'lk_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'], trace: "/tr ace/it's run.log" }),
    }
    const A = { ...BASE_ARGS, workdir: wd, plugin_dir: plug, bootloader_path: path.join(wd, 'fw dir', 'pre loader.img') }
    const r = await run(fn, A, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] }, obs: n => rounds[n],
      plan: { present: true, derived: true, plan: { region_base: '0x2' } } }))
    const shells = r.calls.filter(c => c.isShell)
    const bad = shells.map(c => [c.label, bashSyntax(c)]).filter(x => x[1])
    check('X: every shell command (' + shells.length + ') and heredoc script parses as bash', bad.length === 0, bad.map(x => x[0] + ': ' + x[1]).join(' | '))

    const sr = r.calls.find(c => c.label === 'stage-rungs')
    const rsr = sh(cmdOf(sr), wd)
    let rungsFile = null; try { rungsFile = JSON.parse(fs.readFileSync(path.join(wd, 'stage_rungs.json'), 'utf8')) } catch (e) {}
    check('X: stage_rungs.json maps each rung to its stage and entry PC', rsr.status === 0 && rungsFile && rungsFile.rungs.length === 2 && rungsFile.rungs[0].rung === 'preloader_entry' && rungsFile.rungs[0].stage === 'preloader' && rungsFile.rungs[0].entry_pc === '0x201004' && rungsFile.rungs[1].rung === 'lk_entry' && rungsFile.rungs[1].index === 1, rsr.stderr + JSON.stringify(rungsFile))
    // --- the verify command, run against a stand-in verify.py that prints its argv
    W(path.join(plug, 'scripts', 'verify.py'), 'import json,sys\nprint(json.dumps(sys.argv[1:]))\n')
    W(path.join(wd, 'milestone_tokens.txt'), 'preloader_entry\tfoo\nverify_ok\tSECURE : Signature verification succeed (boot)\tuart\nkernel_alive\tLinux version\tmemdump\n')
    W(path.join(wd, '07_logs', 'kernel_2.log'), '0.000000 Linux version x\n')
    W(path.join(wd, 'verify_ref', 'kernel_Image.img'), 'k')
    const v = r.calls.find(c => c.label === 'verify-stage1')
    const rv = sh(cmdOf(v), wd)
    let argv = []; try { argv = JSON.parse(rv.stdout) } catch (e) {}
    const arg = f => argv[argv.indexOf(f) + 1]
    check('X: verify command runs and passes the round', rv.status === 0 && arg('--round') === '2', rv.stdout + rv.stderr)
    check('X: verify gets the trace path from the observation, with spaces and a quote intact', arg('--trace') === "/tr ace/it's run.log", JSON.stringify(argv))
    check('X: verify gets the memdump log, the kernel image and the stage map', arg('--memdump-log') === path.join(wd, '07_logs', 'kernel_2.log') && arg('--kernel') === path.join(wd, 'verify_ref', 'kernel_Image.img') && arg('--stage-map') === path.join(wd, 'stage_map.json'), JSON.stringify(argv))
    check('X: the verify_ok token (with spaces) arrives as ONE argument', arg('--verify-ok-token') === 'SECURE : Signature verification succeed (boot)', JSON.stringify(argv))
    check('X: container path with a space stays one argument', arg('--container') === path.join(wd, 'fw dir', 'pre loader.img'), JSON.stringify(argv))
    check('X: --bypass-ledger and --negative-console and --shape-budget are passed', arg('--bypass-ledger') === path.join(wd, '06_machine', 'bypasses.md') && arg('--negative-console') === path.join(wd, '07_logs', 'avb_negative.txt') && arg('--shape-budget') === '120', JSON.stringify(argv))
    fs.rmSync(path.join(wd, '07_logs', 'kernel_2.log')); fs.rmSync(path.join(wd, 'verify_ref'), { recursive: true }); fs.rmSync(path.join(wd, 'milestone_tokens.txt'))
    const rv2 = sh(cmdOf(v), wd); let argv2 = []; try { argv2 = JSON.parse(rv2.stdout) } catch (e) {}
    check('X: flags with nothing behind them are left out (no kernel log, no kernel image, no token)', !argv2.includes('--memdump-log') && !argv2.includes('--kernel') && !argv2.includes('--verify-ok-token'), JSON.stringify(argv2))
  })
  await block('X1', async () => {
    // --- the negative round, executed against stand-in scripts
    const wd = mktmp('ws'), plug = fakePlugin({
      'make_negative_image.py': 'import os,sys,json,shutil\nwd=sys.argv[1]\nif os.path.exists(os.path.join(wd,"FAIL_MAKE")):\n    print(json.dumps({"ok":False,"reason":"no vbmeta"})); sys.exit(1)\nshutil.copyfile(os.path.join(wd,"fw","lu0.img"), os.path.join(wd,"fw","lu0_negative.img"))\nprint(json.dumps({"ok":True}))\n',
      'run_full.sh': '#!/usr/bin/env bash\nWD="$1"; N="$5"\necho "$MEDIUM" > "$WD/medium_used.txt"; echo "T=$TIMEOUT P=$TIMEOUT_PROBE args=$*" > "$WD/run_args.txt"\nmkdir -p "$WD/07_logs"\nprintf "guest line one\\nHash does not match\\n" > "$WD/07_logs/console_$N.txt"\nprintf "0.1 kern line\\n" > "$WD/07_logs/kernel_$N.log"\necho "run $N" > "$WD/07_logs/run_$N.summary.txt"\necho OVERWRITTEN > "$WD/fingerprint.json"; echo OVERWRITTEN > "$WD/fingerprint.prev.json"; echo OVERWRITTEN > "$WD/input_summary.json"\n',
    })
    W(path.join(wd, 'fw', 'lu0.img'), 'ORIGINAL-MEDIUM-BYTES')
    W(path.join(wd, 'fingerprint.json'), 'REAL-FP'); W(path.join(wd, 'fingerprint.prev.json'), 'REAL-PREV'); W(path.join(wd, 'input_summary.json'), 'REAL-IN')
    W(path.join(wd, '07_logs', 'console_4.txt'), 'real round 4 console')
    const rounds = { 1: mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'] }) }
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, bootloader_path: '/fw/pre.img' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: n => rounds[n] }))
    const neg = r.calls.find(c => c.label === 'verify-negative-round')
    const rn = sh(cmdOf(neg), wd)
    check('X: negative round command runs', rn.status === 0 && has(rn.stdout, 'negative_round=done'), rn.stdout + rn.stderr)
    check('X: it ran on the negative copy, never on lu0.img', fs.readFileSync(path.join(wd, 'medium_used.txt'), 'utf8').trim() === path.join(wd, 'fw', 'lu0_negative.img'), '')
    check('X: the original medium is untouched', fs.readFileSync(path.join(wd, 'fw', 'lu0.img'), 'utf8') === 'ORIGINAL-MEDIUM-BYTES', '')
    check('X: avb_negative.txt = guest UART console + kernel log text of that round (the "<seconds> " prefix taken off)', fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8') === 'guest line one\nHash does not match\nkern line\n', fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8'))
    check('X: fingerprint.json, fingerprint.prev.json, input_summary.json are put back', ['fingerprint.json:REAL-FP', 'fingerprint.prev.json:REAL-PREV', 'input_summary.json:REAL-IN'].every(x => { const [f, v] = x.split(':'); return fs.readFileSync(path.join(wd, f), 'utf8') === v }), '')
    check('X: no file of the negative round number is left behind (no console_9001)', !fs.existsSync(path.join(wd, '07_logs', 'console_9001.txt')) && !fs.existsSync(path.join(wd, '07_logs', 'kernel_9001.log')) && !fs.existsSync(path.join(wd, '07_logs', 'run_9001.summary.txt')), fs.readdirSync(path.join(wd, '07_logs')).join(','))
    check('X: a real round\'s own files are not touched', fs.readFileSync(path.join(wd, '07_logs', 'console_4.txt'), 'utf8') === 'real round 4 console', '')
    check('X: the probe is off and the timeout is the run timeout', has(fs.readFileSync(path.join(wd, 'run_args.txt'), 'utf8'), 'T=200 P=0') && has(fs.readFileSync(path.join(wd, 'run_args.txt'), 'utf8'), ' 9001 '), fs.readFileSync(path.join(wd, 'run_args.txt'), 'utf8'))
    check('X: the reported console size is the real one', has(rn.stdout, 'console_bytes=' + fs.statSync(path.join(wd, '07_logs', 'avb_negative.txt')).size), rn.stdout)
    // the image cannot be made
    fs.rmSync(path.join(wd, 'medium_used.txt')); W(path.join(wd, 'FAIL_MAKE'), '')
    const rn2 = sh(cmdOf(neg), wd)
    check('X: when the damaged image cannot be made no round is run', has(rn2.stdout, 'negative_round=skipped') && !fs.existsSync(path.join(wd, 'medium_used.txt')), rn2.stdout + rn2.stderr)
  })
  await block('X2', async () => {
    // --- workspace marker, executed
    const plug = fakePlugin({})
    const mk = async wd => { const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug }, async c => c.label === 'check-version' ? { ok: false, state: 'stale', problems: ['x'] } : undefined); return r.calls[0] }
    const ws1 = mktmp('ws'); const c1 = await mk(ws1)
    sh(cmdOf(c1), ws1)
    check('X: a new workspace gets .sboot_version = the plugin version', fs.existsSync(path.join(ws1, '.sboot_version')) && fs.readFileSync(path.join(ws1, '.sboot_version'), 'utf8') === '9.9.9\n', fs.existsSync(path.join(ws1, '.sboot_version')) && fs.readFileSync(path.join(ws1, '.sboot_version'), 'utf8'))
    W(path.join(plug, '.claude-plugin', 'plugin.json'), '{"version": "1.2.3"}')
    sh(cmdOf(c1), ws1)
    check('X: it is never overwritten (a later release does not claim the workspace)', fs.readFileSync(path.join(ws1, '.sboot_version'), 'utf8') === '9.9.9\n', '')
    const ws2 = mktmp('ws'); W(path.join(ws2, 'rounds.jsonl'), '{}\n')
    sh(cmdOf(c1).replace(ws1, ws2), ws2)
    check('X: a resumed workspace that already holds a run is left unmarked on purpose', !fs.existsSync(path.join(ws2, '.sboot_version')), '')
    const ws3 = mktmp('ws'); fs.rmSync(path.join(plug, '.claude-plugin'), { recursive: true })
    const o3 = sh(cmdOf(c1).replace(ws1, ws3), ws3)
    check('X: no readable plugin version -> no marker, and no failure', !fs.existsSync(path.join(ws3, '.sboot_version')) && o3.status === 0, o3.stdout + o3.stderr)
  })
  await block('X3', async () => {
    // --- detect_medium command, executed against a stand-in that prints its argv and the log it was given
    const wd = mktmp('ws'), plug = fakePlugin({ 'detect_medium.py': 'import sys,json\nlog=""\nargs=sys.argv[1:]\nif "--bootloader-log" in args: log=open(args[args.index("--bootloader-log")+1]).read()\nprint(json.dumps({"argv":args,"log":log}))\n' })
    W(path.join(wd, 'fw', 'a.dtb'), 'd'); W(path.join(wd, '02_unpacked', 'b.dtb'), 'd')
    W(path.join(wd, '07_logs', 'console_1.txt'), 'old console\n')
    const consoleNow = path.join(wd, '07_logs', 'console_2.txt')
    W(consoleNow, 'guest: [SD0] Initialized, eMMC45\nqemu-system-aarch64: info: rehost: UFS thing\n1791000000.5 qemu-system-aarch64: info: x\n')
    const rounds = { 1: mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }) }
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, target: 'F1', bootloader_path: path.join(wd, 'pre.img') }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: n => rounds[n],
      medium0: { hci_kind: 'unknown', basis: 'none' } }))
    const d0 = r.calls.find(c => c.label === 'detect-medium'), d1 = r.calls.find(c => c.label === 'detect-medium-1')
    const o0 = JSON.parse(sh(cmdOf(d0), wd).stdout)
    check('X: Build-time detection passes the container and every staged *.dtb', o0.argv.filter((a, i) => o0.argv[i - 1] === '--dtb').sort().join('|') === [path.join(wd, 'pre.img'), path.join(wd, 'fw', 'a.dtb'), path.join(wd, '02_unpacked', 'b.dtb')].sort().join('|'), JSON.stringify(o0.argv))
    check('X: Build-time detection takes the newest console an earlier run left, when there is one', o0.argv.includes('--bootloader-log'), JSON.stringify(o0.argv))
    W(path.join(wd, '07_logs', 'console_1.txt'), 'round one console\nguest: eMMC init ok\n')
    const o1 = JSON.parse(sh(cmdOf(d1), wd).stdout)
    check('X: per-round detection reads that round\'s console, QEMU host lines removed (with or without a timestamp)', o1.argv.includes('--bootloader-log') && !has(o1.log, 'qemu-system') && has(o1.log, 'eMMC init ok'), JSON.stringify(o1))
    check('X: the temporary filtered copy does not survive', !fs.existsSync(path.join(wd, '07_logs', '.guest_for_detect.txt')), '')
  })
  await block('X4', async () => {
    // --- memdump derive command, executed against the REAL memdump_observe.py
    const wd = mktmp('ws')
    const rounds = { 1: mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }) }
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: repo, target: 'F2' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: n => rounds[n] }))
    const pc = r.calls.find(c => /^memdump-plan-1$/.test(c.label))
    const lines = ['bootloader banner', '[0200] reserve-R[3].start: 0x50100000, size: 0x40000 map:0 name:pstore',
      'RAM_CONSOLE pstore_addr:0x50100000, pstore_size:0x40000, pstore_console_size:0x20000, pstore_pmsg_size:0x8000',
      'qemu-system-aarch64: info: rehost: reserve-R[9].start: 0x70000000, size: 0x1000 map:0 name:pstore',
      '1791000000.5 qemu-system-aarch64: info: rehost: pstore_addr:0x71000000, pstore_size:0x2000']
    W(path.join(wd, '07_logs', 'console_1.txt'), lines.join('\n') + '\n')
    const rd = sh(cmdOf(pc), wd)
    check('X: derive command writes memdump_plan.json from the bootloader\'s own lines', rd.status === 0 && has(rd.stdout, 'plan_status=derived') && fs.existsSync(path.join(wd, 'memdump_plan.json')), rd.stdout + rd.stderr)
    const plan = fs.existsSync(path.join(wd, 'memdump_plan.json')) ? JSON.parse(fs.readFileSync(path.join(wd, 'memdump_plan.json'), 'utf8')) : {}
    check('X: our own host lines (a conflicting region) were not read as the bootloader\'s', plan.region_base === '0x50100000' && plan.region_size === 262144 && plan.console_size === 131072, JSON.stringify(plan))
    check('X: no temporary file is left in the workspace', fs.readdirSync(wd).filter(f => f.startsWith('.memdump')).length === 0, fs.readdirSync(wd).join(','))
    const rd2 = sh(cmdOf(pc), wd)
    check('X: a plan that exists is reported present and not re-derived', has(rd2.stdout, 'plan_status=present'), rd2.stdout)
    // a ring with no capacity is not written
    fs.rmSync(path.join(wd, 'memdump_plan.json'))
    W(path.join(wd, '07_logs', 'console_1.txt'), '[0200] reserve-R[3].start: 0x50100000, size: 0x40000 map:0 name:pstore\n')
    const rd3 = sh(cmdOf(pc), wd)
    check('X: a region without a derived ring capacity writes no plan', has(rd3.stdout, 'plan_status=none') && !fs.existsSync(path.join(wd, 'memdump_plan.json')), rd3.stdout + rd3.stderr)
    // nothing about a ring
    W(path.join(wd, '07_logs', 'console_1.txt'), 'just boot noise\n')
    const rd4 = sh(cmdOf(pc), wd)
    check('X: a console that names no ring writes no plan and is not an error', has(rd4.stdout, 'plan_status=none') && !fs.existsSync(path.join(wd, 'memdump_plan.json')), rd4.stdout + rd4.stderr)
    // conflicting regions from the bootloader's own lines are refused
    W(path.join(wd, '07_logs', 'console_1.txt'), 'RAM_CONSOLE pstore_addr:0x1000, pstore_size:0x2000, pstore_console_size:0x100\nRAM_CONSOLE pstore_addr:0x9000, pstore_size:0x2000, pstore_console_size:0x100\n')
    const rd5 = sh(cmdOf(pc), wd)
    check('X: conflicting sources are refused, not guessed', has(rd5.stdout, 'plan_status=none') && !fs.existsSync(path.join(wd, 'memdump_plan.json')), rd5.stdout + rd5.stderr)
  })
  await block('X5', async () => {
    // --- qemu_tree reset / core patch commands report their exit codes
    const wd = mktmp('ws'), plug = fakePlugin({ 'qemu_tree.sh': '#!/usr/bin/env bash\necho \'{"action":"reset","restored":[],"removed":[],"absent":[],"noop":true}\'\nexit ${FAKE_TREE_EXIT:-0}\n', 'patch_qemu_core.py': 'import sys\nprint("ARGS", sys.argv[1:])\nsys.exit(0)\n' })
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, target: 'F1' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs({ milestones_reached: ['preloader_entry'] }) }))
    const t = r.calls.find(c => c.label === 'qemu-tree-reset'), c2 = r.calls.find(c => c.label === 'core-patch')
    const o = sh(cmdOf(t), wd, { FAKE_TREE_EXIT: '2' })
    check('X: the reset command reports qemu_tree.sh\'s own exit code', has(o.stdout, 'qemu_tree_exit=2'), o.stdout)
    const o2 = sh(cmdOf(c2), wd)
    check('X: the core patch command passes the family set and reports its exit code', has(o2.stdout, "'--family', 'mediatek'") && has(o2.stdout, 'patch_exit=0'), o2.stdout)
  })

  // ---------------------------------------------------------------- R: the emitted commands against the REAL scripts
  await block('R1', async () => {
    const wd = mktmp('ws')
    W(path.join(wd, 'bl.bin'), 'x'.repeat(4096))
    W(path.join(wd, '07_logs', 'console_1.txt'), 'preloader banner\n[SD0] Initialized, eMMC45\nqemu-system-aarch64: info: rehost: ufshcd init\n')
    W(path.join(wd, '06_machine', 'machine_full.c'), 'int x;\n')
    W(path.join(wd, '06_machine', 'bypasses.md'), '### #1 x\n- 대상: a\n- 이유: b\n- 방법: c\n- 부작용: d\n')
    W(path.join(wd, 'stage_map.json'), '{}')
    const obs = mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'kernel_entry', 'kernel_alive'], trace: path.join(wd, 'trace.log') })
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: repo, bootloader_path: path.join(wd, 'bl.bin'), runtime_round_cap: 3, negative_test: false },
      responder({ prior: { ...MT_PRIOR, stages: [A64_STAGE] }, obs: () => obs }))
    const parse = out => { try { return JSON.parse(out) } catch (e) { return null } }
    const v1 = r.calls.find(c => c.label === 'verify-stage1')
    const rv = sh(cmdOf(v1), wd)
    const jv = parse(rv.stdout)
    check('R: the real verify.py accepts every flag of the emitted verify command and measures', rv.status === 0 && jv && jv.verdict && jv.verify_bypass && jv.flow === 'unified', rv.stdout.slice(0, 200) + rv.stderr.slice(0, 300))
    const pp = r.calls.find(c => c.label === 'verify-prep')
    const rp = sh(cmdOf(pp), wd)
    check('R: the real verify_prep.py accepts the emitted prep command and reports ok', rp.status === 0 && /"ok": true/.test(rp.stdout), rp.stdout.slice(0, 200) + rp.stderr.slice(0, 300))
    const d1 = r.calls.find(c => c.label === 'detect-medium-1')
    const rd = sh(cmdOf(d1), wd)
    const jd = parse(rd.stdout)
    check('R: the real detect_medium.py reads the bootloader\'s eMMC line and ignores our own host line naming UFS', rd.status === 0 && jd && jd.hci_kind === 'emmc' && jd.basis === 'bootloader_log', rd.stdout.slice(0, 300) + rd.stderr.slice(0, 200))
    const sf = await run(fn, { ...BASE_ARGS, soc_family: 'exynos', arch: 'arm64', workdir: wd, plugin_dir: repo, bootloader_path: path.join(wd, 'bl.bin'), runtime_round_cap: 3, negative_test: false },
      responder({ family: 'exynos', prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [A64_STAGE] }, obs: () => mkObs({ milestone: 'kernel_alive', milestones_reached: ['preloader_entry', 'shell', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive'], trace: path.join(wd, 'trace.log') }) }))
    const rs = sh(cmdOf(sf.calls.find(c => c.label === 'verify-stage1')), wd)
    check('R: the real verify.py accepts --surface shell --input-token help as well', rs.status === 0 && parse(rs.stdout) && parse(rs.stdout).verdict, rs.stdout.slice(0, 200) + rs.stderr.slice(0, 300))
  })

  await block('R2', async () => {
    // The prompts name flags of scripts the PIPELINE does not run (an agent does). They must exist.
    const help = (script, ...a) => { const r = spawnSync('python3', [path.join(repo, 'scripts', script), ...a], { encoding: 'utf8', env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } }); return r.stdout + r.stderr }
    const src = fs.readFileSync(PJ, 'utf8')
    const pairs = [
      ['build_lu.py', ['--help'], ['--medium'], 'build_lu.py --medium'],
      ['stage_map.py', ['--help'], ['--origin', '--partition', '--arch', '--profile', '--out'], 'stage_map.py --origin/--partition/--arch/--profile/--out'],
      ['patch_qemu_core.py', ['--help'], ['--family'], 'patch_qemu_core.py --family'],
      ['memdump_observe.py', ['derive', '--help'], ['--bootloader-log', '--cmdline-file', '--out'], 'memdump_observe.py derive'],
      ['verify_prep.py', ['--help'], ['--round', '--flatten', '--label'], 'verify_prep.py'],
      ['detect_medium.py', ['--help'], ['--dtb', '--bootloader-log'], 'detect_medium.py'],
      ['patch_kernel.py', [], ['<Image>', '<Image.patched>', '<sites.json>'], 'patch_kernel.py (three arguments)'],
    ]
    for (const [script, args_, flags, what] of pairs) {
      const out_ = help(script, ...args_)
      check('R: ' + what + ' takes what the pipeline asks for', flags.every(f => out_.includes(f)), flags.filter(f => !out_.includes(f)).join(',') + ' missing from ' + script)
    }
    const tree = spawnSync('bash', [path.join(repo, 'scripts', 'qemu_tree.sh')], { encoding: 'utf8' })
    check('R: qemu_tree.sh knows reset and record', /reset\|status\|record/.test(tree.stderr + tree.stdout), tree.stderr + tree.stdout)
  })

  // ---------------------------------------------------------------- N: rungs and rebuild details
  await block('N1', async () => {
    const stages = [
      { name: 'lk', arch: 'aarch32', origin: 'medium', state: 'exec' },
      { name: 'lk', arch: 'aarch32', origin: 'medium', state: 'exec' },
      { name: 'BL 2/x', arch: 'aarch64', origin: 'handoff', state: 'exec' },
      { name: 'enc', arch: 'aarch64', origin: 'container', state: 'encrypted' },
    ]
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1, bl_surface: 'shell' }, responder({ prior: { ...MT_PRIOR, bl_surface: 'shell', stages }, obs: () => mkObs() }))
    const g = (r.calls.find(c => c.label === 'run-1') || {}).prompt || ''
    check('N: duplicate stage names get distinct rungs, odd characters are replaced, an ordinary name is untouched',
      has(g, "'lk_entry,lk1_entry,BL_2_x_entry,shell,medium_up") || has(g, 'lk_entry,lk1_entry,BL_2_x_entry,shell,medium_up'), g.slice(g.indexOf('run_round.sh'), g.indexOf('run_round.sh') + 300))
    check('N: an encrypted stage gets no rung and is logged as a skip to be documented', r.logs.some(l => has(l, '건너뛰는 스테이지 1개') && has(l, 'enc(encrypted)')), r.logs.join('\n'))
  })
  await block('N2', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs(),
      supervisor: () => ({ route: 'rebuild', layer: 'build', build_change: { change_key: 'entry-pc', change: 'enter at the derived entry', reason: 'wrong premise' } }) }))
    const rb = byLabel(r, /^rebuild-1$/)[0]
    check('N: a supervisor rebuild goes through the same build agent, with the family kit and the exact change', rb && has(rb.prompt, 'REBUILD') && has(rb.prompt, 'enter at the derived entry') && has(rb.prompt, FAM_LINE + '\n'), rb && rb.prompt.slice(0, 300))
    check('N: the rebuild does not reset the QEMU tree or re-apply the core patch', byLabel(r, /^qemu-tree-reset$/).length === 1 && byLabel(r, /^core-patch$/).length === 1, r.calls.map(c => c.label).join(' '))
  })

  // ---------------------------------------------------------------- U: what kernel_alive says about the banner
  // A UART match is a plain string match: its record carries no `via`, so nothing measured whether
  // the banner was seen. The pipeline must not write "banner observed" for it.
  await block('U', async () => {
    const ALL = ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive']
    const UART_EV = { channel: 'uart', note: 'UART 콘솔 토큰 일치 — 커널 시각·태스크 접두는 검증하지 않음' }
    const MEM_BANNER = { channel: 'memdump', token: 'Linux version', kernel_time: 0, task: 'swapper', banner: true, via: 'banner', note: '' }
    const MEM_ALT = { channel: 'memdump', token: 'Freeing unused kernel memory', kernel_time: 12.5, task: 'swapper', banner: false, via: 'alternate', note: '배너(Linux version) 미관측 — 대체 토큰으로 판정' }
    const go = ev => run(fn, { ...BASE_ARGS, runtime_round_cap: 3, negative_test: false },
      responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs({ milestone: 'kernel_alive', milestones_reached: ALL, kernel_alive_evidence: ev }) }))
    const goal1 = r => (byLabel(r, /^goal-1$/)[0] || {}).prompt || ''
    const rU = await go(UART_EV), rB = await go(MEM_BANNER), rA = await go(MEM_ALT), rN = await go(null)
    check('U: UART kernel_alive is journaled as "banner not verified"', has(goal1(rU), '배너 관측 여부 미검증'), goal1(rU))
    check('U: ... and never as "banner observed"', !/배너 관측(?! 여부)/.test(goal1(rU)) && !has(goal1(rU), '배너 미관측'), goal1(rU))
    check('U: a memdump hit that says via=banner is journaled as observed', /— 배너 관측(?! 여부)/.test(goal1(rB)) && !has(goal1(rB), '미검증'), goal1(rB))
    check('U: an alternate token is journaled as banner NOT observed', has(goal1(rA), '배너 미관측 (대체 토큰으로 판정)'), goal1(rA))
    check('U: no evidence record at all is said, not defaulted', has(goal1(rN), 'kernel_alive 근거 기록 없음'), goal1(rN))
    check('U: the result carries what kernel_alive rests on',
      rU.result?.kernel_alive_basis?.banner === 'unverified' && rU.result?.kernel_alive_basis?.channel === 'uart' &&
      rB.result?.kernel_alive_basis?.banner === 'observed' && rA.result?.kernel_alive_basis?.banner === 'not_observed' &&
      rN.result?.kernel_alive_basis?.banner === 'unknown', JSON.stringify([rU, rB, rA, rN].map(x => x.result?.kernel_alive_basis)))
    const supU = byLabel(rU, /^supervisor-1$/)[0]
    check('U: the supervisor is told the UART banner is not verified (not "observed", not "missing")', supU && has(supU.prompt, 'is NOT verified') && !has(supU.prompt, 'banner itself was NOT observed'), supU && supU.prompt.slice(0, 200))
    check('U: the kit README is told to say "NOT VERIFIED" for a UART match', has((byLabel(rU, /^package$/)[0] || {}).prompt, 'kernel banner is NOT VERIFIED') && has((byLabel(rB, /^package$/)[0] || {}).prompt, 'kernel banner is OBSERVED'), '')
    const an = byLabel(rU, /^analyze$/)[0].prompt
    check('U: the analyst is told the timestamp-and-task bar is the memdump channel\'s', has(an, '- memdump: an alternate counts only when its line carries a kernel timestamp') && has(an, '- uart: a plain string match') && has(an, 'NOT VERIFIED on this channel'), an.slice(an.indexOf('kernel_entry'), an.indexOf('kernel_entry') + 900))
    check('U: the old sentence that gave BOTH channels the timestamp bar is gone', !has(an, 'An alternate counts only when its line carries a kernel\n   timestamp and the task'), '')
  })

  // ---------------------------------------------------------------- Q: a stop knows what the ledger holds
  await block('Q', async () => {
    const SKIP = ['preloader_entry', 'verify_ok']        // medium_up, partitions never seen
    const stopRun = (extra, cfg) => run(fn, { ...BASE_ARGS, ...extra }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: n => mkObs({ milestone: 'verify_ok', milestones_reached: SKIP, stop: n === 2, stop_reason: n === 2 ? 'EXHAUSTED' : null }),
      supervisor: n => ({ route: n === 2 ? 'stop' : 'fault-classifier' }), ...cfg }))
    const r = await stopRun({}, { stopBypass: { f_rows: 2, ledger: 'present' } })
    const res = r.result || {}
    check('Q: the run stopped on the measured stop', res.stopped === true && res.stop_reason === 'EXHAUSTED', JSON.stringify([res.stopped, res.stop_reason]))
    check('Q: verify_ok observed behind 2 ledger bypass rows is reached_bypassed in the stop result', res.rung_states?.verify_ok === 'reached_bypassed', JSON.stringify(res.rung_states))
    check('Q: a rung stepped over (never seen) is still not_reached', res.rung_states?.medium_up === 'not_reached' && res.rung_states?.preloader_entry === 'reached', JSON.stringify(res.rung_states))
    check('Q: the stop result says how many and on what basis', res.verify_bypass?.count === 2 && res.verify_bypass?.assessed === true && has(res.verify_bypass?.basis, '표지 F'), JSON.stringify(res.verify_bypass))
    check('Q: the stop is logged with the count', r.logs.some(l => has(l, 'reached_bypassed') && has(l, '2건')), r.logs.join('\n'))
    const sc = byLabel(r, /^session-close-stop$/)[0]
    check('Q: the session-end line counts OBSERVED rungs (2/6), not the index the loop advanced to (4/6)', sc && has(sc.prompt, '도달 2/6') && !has(sc.prompt, '도달 4/6'), sc && sc.prompt)
    check('Q: the journal also carries the bypass state at the stop', sc && has(sc.prompt, 'journal.sh') && has(sc.prompt, '검증 우회(표지 F) 2건'), sc && sc.prompt)
    check('Q: the ledger is asked after the stop was decided, before the hand-over is closed', (() => { const o = r.calls.map(c => c.label); return o.indexOf('stop-report') < o.indexOf('stop-bypass-count') && o.indexOf('stop-bypass-count') < o.indexOf('session-close-stop') })(), r.calls.map(c => c.label).join(' '))
    // no ledger rows: plain reached
    const r0 = await stopRun({}, { stopBypass: { f_rows: 0, ledger: 'present' } })
    check('Q: no flagged row -> verify_ok stays plain reached', r0.result?.rung_states?.verify_ok === 'reached' && r0.result?.verify_bypass?.count === 0, JSON.stringify(r0.result && [r0.result.rung_states, r0.result.verify_bypass]))
    // the ledger could not be read: not zero, and said
    const rn = await stopRun({}, { override: async c => c.label === 'stop-bypass-count' ? null : undefined })
    check('Q: an unreadable ledger is "not assessed", never silently zero', rn.result?.verify_bypass?.assessed === false && rn.result?.verify_bypass?.count === null && rn.logs.some(l => has(l, '판정하지 못했습니다')), JSON.stringify(rn.result?.verify_bypass))
    // verify_ok never observed: nothing to qualify, nothing asked
    const rv = await run(fn, { ...BASE_ARGS }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: n => mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'], stop: n === 1, stop_reason: n === 1 ? 'EXHAUSTED' : null }), supervisor: () => ({ route: 'stop' }) }))
    check('Q: verify_ok not observed -> the ledger is not read for it', !rv.calls.some(c => c.label === 'stop-bypass-count') && rv.result?.rung_states?.verify_ok === 'not_reached', JSON.stringify(rv.result?.rung_states))
    // the runtime round cap is a stop too
    const rc = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'verify_ok', milestones_reached: SKIP }), stopBypass: { f_rows: 1, ledger: 'present' } }))
    check('Q: RUNTIME_ROUND_CAP reports verify_ok reached_bypassed too', rc.result?.stop_reason === 'RUNTIME_ROUND_CAP' && rc.result?.rung_states?.verify_ok === 'reached_bypassed' && rc.result?.verify_bypass?.count === 1, JSON.stringify(rc.result && [rc.result.stop_reason, rc.result.rung_states, rc.result.verify_bypass]))
    const cap = byLabel(rc, /^resume-round-cap$/)[0]
    check('Q: the round-cap hand-over counts observed rungs (2/6), not the advanced index', cap && has(cap.prompt, '도달 2/6') && has(cap.prompt, '검증 우회(표지 F) 1건'), cap && cap.prompt)
  })
  await block('Q2', async () => {
    // --- the emitted ledger command, executed, against the REAL ledger parser (verify_gates.parse_ledger).
    // The two must agree on what an F-marked entry is; a ledger shape one of them reads differently is drift.
    const wd = mktmp('ws')
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'verify_ok', milestones_reached: ['preloader_entry', 'verify_ok'] }) }))
    const call = r.calls.find(c => c.label === 'stop-bypass-count')
    check('Q: the ledger command was emitted and parses as bash', !!call && bashSyntax(call) === '', call && bashSyntax(call))
    const meta = (kinds, marks) => `- 메타: 종류=${kinds}; 표지=${marks}; 출처=A; 도출=semi\n`
    const entry = (id, m) => `### #${id} 우회 ${id}\n- 대상: t${id}\n- 이유: r\n- 방법: m\n- 부작용: s\n${m}\n`
    const FX = {
      'two flagged of three entries': [entry(1, meta('P', 'F,L')) + entry(2, meta('S', 'K')) + entry(3, '') + entry(4, meta('P', 'L, F')), 2],
      'bold meta label': ['### #1 x\n- 대상: a\n- **메타**: 종류=P; 표지=L,F; 출처=A\n- 이유: r\n', 1],
      'full-width colon and semicolon': ['### #1 x\n- 대상: a\n- 메타：종류=P； 표지=F\n', 1],
      'a fenced block holds a fake heading and a fake flag': ['### #1 x\n- 대상: a\n- 메타: 표지=L\n```\n### #9 fake\n- 메타: 표지=F\n```\n', 0],
      'two meta lines in one entry count once': ['### #1 x\n- 대상: a\n- 메타: 표지=F\n- 메타: 표지=F,L\n### #2 y\n- 대상: b\n', 1],
      'no flag, dash and an invalid word': ['### #1 x\n- 대상: a\n- 메타: 표지=-\n### #2 y\n- 대상: b\n- 메타: 표지=FK\n', 0],
      'an F in another key is not a flag': ['### #1 x\n- 대상: a\n- 메타: 종류=P; 근거=표지 F 아님\n', 0],
      'no meta lines at all': ['### #1 x\n- 대상: a\n- 이유: r\n- 방법: m\n- 부작용: s\n', 0],
    }
    const py = text => {
      W(path.join(wd, 'ledger_fx.md'), text)
      const o = spawnSync('python3', ['-c', 'import sys,json; sys.path.insert(0, sys.argv[1]); import verify_gates as v; es = v.parse_ledger(open(sys.argv[2], encoding="utf-8").read()); print(sum(1 for e in es if "F" in ((e.get("meta") or {}).get("표지") or [])))', path.join(repo, 'scripts'), path.join(wd, 'ledger_fx.md')], { encoding: 'utf8', env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } })
      return Number(o.stdout.trim())
    }
    for (const [name, [text, want]] of Object.entries(FX)) {
      W(path.join(wd, '06_machine', 'bypasses.md'), text)
      const o = sh(cmdOf(call), wd)
      const got = Number((/f_rows=(\d+)/.exec(o.stdout) || [])[1])
      check('Q: ledger count — ' + name + ' (' + want + ', the real parser agrees)', got === want && py(text) === want && has(o.stdout, 'ledger=present'), o.stdout + o.stderr + ' parser=' + py(text))
    }
    fs.rmSync(path.join(wd, '06_machine', 'bypasses.md'))
    const oa = sh(cmdOf(call), wd)
    check('Q: no ledger file -> ledger=absent, f_rows=0 (nothing recorded, and said so)', has(oa.stdout, 'ledger=absent') && has(oa.stdout, 'f_rows=0'), oa.stdout + oa.stderr)
  })

  // ---------------------------------------------------------------- K2: every delegated prompt names the kernel log
  await block('K2', async () => {
    const planOn = { present: true, derived: true, plan: { region_base: '0x1', region_size: 4096, console_size: 1024, source: 'lk_log', evidence: 'e' } }
    const base = { prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, plan: planOn,
      supervisor: () => ({ route: 'fault-classifier' }),
      classify: () => ({ category: 'mmc_partition_scan_failed', fixer_ranking: [{ fixer: 'fixer-storage', rank: 1 }] }),
      fixer: { fixer: 'x', not_mine: true, no_new_change: false } }
    const obsK = o => () => mkObs({ milestone: 'none', escalate_to_analyst: true, ...o })
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base,
      obs: obsK({ channels: { uart_bytes: 4, kernel_lines: 900, host_lines: 3 }, kernel_uniq: 800, kernel_last_time: 30 }) }))
    const KL = '/wd/07_logs/kernel_1.log', HL = '/wd/07_logs/host_1.txt'
    const sites = { supervisor: byLabel(r, /^supervisor-1$/)[0], classifier: byLabel(r, /^classify-1$/)[0], escalation: byLabel(r, /^escalate-1$/)[0],
      'specialist fixer': byLabel(r, /^fixer-storage-1$/)[0], 'general fixer': byLabel(r, /^general-1$/)[0] }
    for (const [k, c] of Object.entries(sites)) check('K: the ' + k + ' prompt names the kernel log of the round and says it is guest evidence', !!c && has(c.prompt, 'kernel log: ' + KL) && has(c.prompt, 'GUEST evidence'), c ? c.prompt.slice(0, 120) : 'no such call')
    check('K: the host log is named as the machine speaking, not as guest evidence', Object.values(sites).every(c => c && has(c.prompt, 'host log: ' + HL) && has(c.prompt, 'never evidence about the guest')), '')
    // memory-dump channel on, kernel silent this round: the path is still named, with its line count
    const r2 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base, obs: obsK({}) }))
    const s2 = byLabel(r2, /^supervisor-1$/)[0], c2 = byLabel(r2, /^classify-1$/)[0]
    check('K: with the channel on and an empty kernel log this round the path is named with "0 lines" (a silent kernel log is an observation)', s2 && c2 && has(s2.prompt, 'kernel log: ' + KL) && has(s2.prompt, '(0 lines this round)') && has(c2.prompt, 'kernel log: ' + KL), s2 && s2.prompt.slice(0, 200))
    check('K: no host log is named when the round had no host lines', s2 && !has(s2.prompt, 'host log:'), '')
    // UART only, no plan: nothing is invented
    const r3 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base, plan: undefined, obs: obsK({}) }))
    const s3 = byLabel(r3, /^supervisor-1$/)[0]
    check('K: with no memory-dump channel and no kernel lines no kernel log is named', s3 && !has(s3.prompt, 'kernel log:') && !has(s3.prompt, 'kernel_1.log'), s3 && s3.prompt.slice(0, 200))
    // the observation may name its own paths (run_round.sh); they win over the default
    const r4 = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base,
      obs: obsK({ channels: { uart_bytes: 4, kernel_lines: 5, host_lines: 0 }, kernel_log: '/elsewhere/k.log' }) }))
    const s4 = byLabel(r4, /^supervisor-1$/)[0]
    check('K: a kernel_log path carried by the observation is the one named', s4 && has(s4.prompt, 'kernel log: /elsewhere/k.log') && !has(s4.prompt, KL), s4 && s4.prompt.slice(0, 200))
  })

  // ---------------------------------------------------------------- X6: a console is not text
  await block('X6', async () => {
    // the emitted commands, executed on a console that holds a NUL and bytes that are not UTF-8
    const bin = (...parts) => Buffer.concat(parts.map(x => typeof x === 'string' ? Buffer.from(x, 'latin1') : Buffer.from(x)))
    const wd = mktmp('ws'), plug = fakePlugin({ 'detect_medium.py': 'import sys,json\nargs=sys.argv[1:]\nlog=open(args[args.index("--bootloader-log")+1],"rb").read().decode("latin-1") if "--bootloader-log" in args else None\nprint(json.dumps({"argv":args,"log":log}))\n' })
    const con = bin('guest: [SD0] Initialized, eMMC45\n', [0x00, 0xff, 0xfe], ' junk\nqemu-system-aarch64: info: rehost: UFS thing\n1791000000.5 qemu-system-aarch64: info: x\nlater guest line\n')
    W(path.join(wd, '07_logs', 'console_2.txt'), '')
    fs.writeFileSync(path.join(wd, '07_logs', 'console_2.txt'), con)
    const rounds = { 1: mkObs({ milestone: 'preloader_entry', milestones_reached: ['preloader_entry'] }) }
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, target: 'F1', bootloader_path: path.join(wd, 'pre.img') }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: n => rounds[n], medium0: { hci_kind: 'unknown', basis: 'none' } }))
    const d1 = r.calls.find(c => c.label === 'detect-medium-1')
    const o1 = sh(cmdOf(d1).replace('console_1.txt', 'console_2.txt'), wd)
    let j1 = null; try { j1 = JSON.parse(o1.stdout) } catch (e) {}
    check('X: a console with a NUL and non-UTF-8 bytes still reaches detect_medium (the guest lines, host lines out)', j1 && has(j1.log, 'eMMC45') && has(j1.log, 'later guest line') && !has(j1.log, 'qemu-system') && j1.log.includes('\u0000') && j1.log.includes('ÿ'), o1.stdout + o1.stderr)
    check('X: nothing is said on stderr when the filter worked', !has(o1.stderr, 'guest_filter'), o1.stderr)
    // every line a host line: the medium is decided from the device tree, and that is said
    fs.writeFileSync(path.join(wd, '07_logs', 'console_2.txt'), 'qemu-system-aarch64: info: a\n1791000000.5 qemu-system-aarch64: info: b\n')
    const o2 = sh(cmdOf(d1).replace('console_1.txt', 'console_2.txt'), wd)
    check('X: a console of only host lines is reported (guest_filter=empty), not read as "the bootloader said nothing"', has(o2.stderr, 'guest_filter=empty') && o2.status === 0, o2.stdout + o2.stderr)
    // the memory-dump derive, against the REAL memdump_observe.py
    const wd2 = mktmp('ws')
    const r2 = await run(fn, { ...BASE_ARGS, workdir: wd2, plugin_dir: repo, target: 'F2' }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: n => rounds[n] }))
    const pc = r2.calls.find(c => /^memdump-plan-1$/.test(c.label))
    fs.mkdirSync(path.join(wd2, '07_logs'), { recursive: true })
    fs.writeFileSync(path.join(wd2, '07_logs', 'console_1.txt'), bin('bootloader banner\n', [0x00, 0xff, 0xfe], ' junk\n[0200] reserve-R[3].start: 0x50100000, size: 0x40000 map:0 name:pstore\n',
      'RAM_CONSOLE pstore_addr:0x50100000, pstore_size:0x40000, pstore_console_size:0x20000, pstore_pmsg_size:0x8000\n', 'qemu-system-aarch64: info: rehost: reserve-R[9].start: 0x70000000, size: 0x1000 map:0 name:pstore\n'))
    const rd = sh(cmdOf(pc), wd2)
    let plan = {}; try { plan = JSON.parse(fs.readFileSync(path.join(wd2, 'memdump_plan.json'), 'utf8')) } catch (e) {}
    check('X: the ring is derived from a console that holds a NUL and non-UTF-8 bytes (the memory-dump channel is not lost to the filter)', has(rd.stdout, 'plan_status=derived') && plan.region_base === '0x50100000' && plan.console_size === 131072, rd.stdout + rd.stderr + JSON.stringify(plan))
    // all host lines: the reason says so
    fs.rmSync(path.join(wd2, 'memdump_plan.json'))
    fs.writeFileSync(path.join(wd2, '07_logs', 'console_1.txt'), 'qemu-system-aarch64: info: a\n')
    const rh = sh(cmdOf(pc), wd2)
    check('X: a console of only host lines writes no plan and says why', has(rh.stdout, 'plan_status=none') && has(rh.stdout, '게스트 줄이 없습니다') && !fs.existsSync(path.join(wd2, 'memdump_plan.json')), rh.stdout + rh.stderr)
    // the filter itself failing (grep exits 2) is reported, never swallowed
    const stub = mktmp('stub'); W(path.join(stub, 'grep'), '#!/bin/sh\nexit 2\n'); fs.chmodSync(path.join(stub, 'grep'), 0o755)
    const envNoFn = { PATH: stub + path.delimiter + process.env.PATH }
    for (const k of Object.keys(process.env)) if (k.startsWith('BASH_FUNC_grep')) envNoFn[k] = undefined
    fs.writeFileSync(path.join(wd2, '07_logs', 'console_1.txt'), 'something\n')
    const rf = sh(cmdOf(pc), wd2, envNoFn)
    check('X: a failing filter is reported with its exit code and no plan is written', has(rf.stdout, 'plan_status=none') && has(rf.stdout, 'grep 종료코드 2') && !fs.existsSync(path.join(wd2, 'memdump_plan.json')), rf.stdout + rf.stderr)
    const rf2 = sh(cmdOf(d1).split(wd).join(wd2), wd2, envNoFn)
    check('X: detect_medium is told when the filter failed', has(rf2.stderr, 'guest_filter=failed grep_exit=2'), rf2.stdout + rf2.stderr)
  })

  // ---------------------------------------------------------------- X7: the negative console meets the real verifier
  await block('X7', async () => {
    // The seam: avb_negative.txt is written by the pipeline and judged by the real verify.py against the
    // intact round's console. kernel_N.log lines carry "<seconds> "; the intact side has it taken off.
    const wd = mktmp('ws')
    const stand = {
      'make_negative_image.py': 'import os,sys,json,shutil\nwd=sys.argv[1]\nshutil.copyfile(os.path.join(wd,"fw","lu0.img"), os.path.join(wd,"fw","lu0_negative.img"))\nprint(json.dumps({"ok":True}))\n',
      'run_full.sh': '#!/usr/bin/env bash\nWD="$1"; N="$5"\nmkdir -p "$WD/07_logs"\nprintf "%b" "$FAKE_CON" > "$WD/07_logs/console_$N.txt"\nprintf "%b" "$FAKE_KLOG" > "$WD/07_logs/kernel_$N.log"\n',
    }
    const plug = fakePlugin(stand)
    W(path.join(wd, 'bl.bin'), 'x'.repeat(4096))
    W(path.join(wd, 'fw', 'lu0.img'), 'MEDIUM')
    W(path.join(wd, '06_machine', 'machine_full.c'), 'int x;\n')
    W(path.join(wd, '06_machine', 'bypasses.md'), '### #1 x\n- 대상: a\n- 이유: b\n- 방법: c\n- 부작용: d\n')
    W(path.join(wd, 'stage_map.json'), '{}')
    const INTACT_K = '1.234 avb: verification failed for vbmeta\n2.000 init: started\n'
    W(path.join(wd, '07_logs', 'console_1.txt'), 'boot line\n')
    W(path.join(wd, '07_logs', 'kernel_1.log'), INTACT_K)
    const ALL = ['preloader_entry', 'medium_up', 'partitions', 'verify_ok', 'kernel_entry', 'kernel_alive']
    const cfg = { prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs({ milestone: 'kernel_alive', milestones_reached: ALL, trace: path.join(wd, 'trace.log') }) }
    const rPlug = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, bootloader_path: path.join(wd, 'bl.bin') }, responder(cfg))
    const rRepo = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: repo, bootloader_path: path.join(wd, 'bl.bin') }, responder(cfg))
    const negCmd = cmdOf(rPlug.calls.find(c => c.label === 'verify-negative-round'))
    const verCmd = cmdOf(rRepo.calls.find(c => c.label === 'verify-stage1-final'))
    const measure = env => {
      const n = sh(negCmd, wd, env)
      const v = sh(verCmd, wd)
      let j = null; try { j = JSON.parse(v.stdout) } catch (e) {}
      return { n, v, neg: j && j.verify_bypass && j.verify_bypass.negative_test, j }
    }
    // (1) the corrupted run printed exactly what the intact run printed: a stubbed verifier. NOT rejected.
    const same = measure({ FAKE_CON: 'boot line\\n', FAKE_KLOG: INTACT_K.replace(/\n/g, '\\n') })
    check('X: the negative console = the guest lines, kernel log timestamps off', has(fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8'), 'avb: verification failed for vbmeta') && !/^\d/m.test(fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8').replace(/^boot line\n/, '')), fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8'))
    check('X: seam — identical intact and corrupted runs are NOT reported as a rejected image (a stubbed verifier)', same.neg && same.neg.rejected === false && same.neg.new_failure_lines.length === 0, same.v.stdout.slice(0, 300) + same.v.stderr.slice(0, 300) + same.n.stderr)
    check('X: ... and the verification-bypass report counts the unrejected corruption', same.j && same.j.verify_bypass.signals.some(x => x.id === 'negative_test' && x.count === 1), '')
    // (2) the corrupted run printed a failure the intact one did not: rejected, timestamp not part of the line
    const diff = measure({ FAKE_CON: 'boot line\\n', FAKE_KLOG: (INTACT_K + '3.500 avb: vbmeta digest mismatch\n').replace(/\n/g, '\\n') })
    check('X: seam — a failure line only the corrupted run printed IS a rejection, and is quoted without the kernel time', diff.neg && diff.neg.rejected === true && diff.neg.new_failure_lines.length === 1 && diff.neg.new_failure_lines[0] === 'avb: vbmeta digest mismatch', JSON.stringify(diff.neg))
    // (3) a UART console with no final newline must not swallow the first kernel line
    const nonl = measure({ FAKE_CON: 'boot line', FAKE_KLOG: '5.000 avb: vbmeta digest mismatch\\n' })
    const txt = fs.readFileSync(path.join(wd, '07_logs', 'avb_negative.txt'), 'utf8')
    check('X: a console with no final newline keeps its last line and the first kernel line apart', txt === 'boot line\navb: vbmeta digest mismatch\n', JSON.stringify(txt))
  })

  // ---------------------------------------------------------------- T: the token file meets the ladder
  await block('T', async () => {
    const TWO = [MT_STAGES[0], MT_STAGES[2]]                 // preloader, lk -> preloader_entry, lk_entry
    const A = { ...BASE_ARGS, runtime_round_cap: 1 }
    const goodCfg = { prior: { ...MT_PRIOR, stages: TWO }, obs: () => mkObs() }
    const r = await run(fn, A, responder(goodCfg))
    const an = byLabel(r, /^analyze$/)[0].prompt
    check('T: the analyst is given the stage-rung rule and the tail of the ladder, not a placeholder ladder', has(an, '`<stage name>_entry`') && has(an, 'medium_up, partitions, verify_ok, kernel_entry, kernel_alive') && !has(an, 'stage_entry'), an.slice(an.indexOf('8. MILESTONE'), an.indexOf('8. MILESTONE') + 700))
    check('T: a token file that matches the ladder is not corrected', byLabel(r, /^analyze-tokens$/).length === 0 && byLabel(r, /^milestone-token-check$/).length === 1 && byLabel(r, /^milestone-token-recheck$/).length === 0, r.calls.map(c => c.label).slice(0, 14).join(' '))
    check('T: nothing is flagged in the result when the file matches', Array.isArray(r.result?.milestone_token_problems) && r.result.milestone_token_problems.length === 0, JSON.stringify(r.result?.milestone_token_problems))
    check('T: the check runs after the stage map is final and before Build', (() => { const o = r.calls.map(c => c.label); return o.indexOf('stage-rungs') < o.indexOf('milestone-token-check') && o.indexOf('milestone-token-check') < o.indexOf('qemu-tree-reset') })(), r.calls.map(c => c.label).slice(0, 14).join(' '))
    // the analyst named its rungs after the stages, not after the ladder
    const rBad = await run(fn, A, responder({ ...goodCfg, tokens: L => L === 'milestone-token-check'
      ? { tokens_file: 'present', unknown_rungs: ['preloader', 'lk'], first_rung_token: false }
      : { tokens_file: 'present', unknown_rungs: [], first_rung_token: true } }))
    const fix = byLabel(rBad, /^analyze-tokens$/)
    check('T: names that are no rung of the ladder cost exactly one correction, then a re-check', fix.length === 1 && byLabel(rBad, /^milestone-token-recheck$/).length === 1, rBad.calls.map(c => c.label).slice(0, 16).join(' '))
    const fp = fix[0] ? fix[0].prompt : ''
    check('T: the correction carries the exact ladder and each rung with the stage it stands for', has(fp, 'preloader_entry, lk_entry, medium_up') && has(fp, 'preloader_entry  <- stage "preloader" (index 0') && has(fp, 'lk_entry  <- stage "lk" (index 1'), fp.slice(0, 700))
    check('T: the correction names what was wrong, forbids moving a token between stages and inventing a first-stage token', has(fp, '사다리에 없는 칸 이름: preloader, lk') && has(fp, '첫 스테이지 칸 preloader_entry') && has(fp, 'Never move a token to a different stage') && has(fp, 'never invent one'), fp)
    check('T: the correction goes to the static-analyzer with the family kit', byLabel(rBad, /^analyze-tokens$/)[0].agentType === 'static-analyzer' && has(fp, FAM_LINE + '\n') && has(fp, RB_LINE + '\n'), '')
    check('T: a correction that worked leaves no problem and no decision about a mismatch', (rBad.result?.milestone_token_problems ?? []).length === 0 && byLabel(rBad, /^token-mismatch-decision$/).length === 0, JSON.stringify(rBad.result?.milestone_token_problems))
    // still wrong after the correction: said loudly, recorded, the run goes on (no firmware fact was established)
    const rStill = await run(fn, A, responder({ ...goodCfg, tokens: () => ({ tokens_file: 'present', unknown_rungs: [], first_rung_token: false }) }))
    check('T: a first-stage rung still without a token after the correction is reported loudly and recorded in the result', (rStill.result?.milestone_token_problems ?? []).some(x => has(x, 'preloader_entry')) && rStill.logs.some(l => has(l, '★ 경고') && has(l, 'preloader_entry')) && byLabel(rStill, /^token-mismatch-decision$/).length === 1, JSON.stringify(rStill.result?.milestone_token_problems) + rStill.logs.join('\n'))
    check('T: ... and it is not a stop (the run goes on to Build)', rStill.calls.some(c => c.label === 'build') && byLabel(rStill, /^analyze-tokens$/).length === 1, '')
    // no token file at all
    const rNone = await run(fn, A, responder({ ...goodCfg, tokens: () => ({ tokens_file: 'missing' }) }))
    check('T: a missing token file is a problem too', byLabel(rNone, /^analyze-tokens$/).length === 1 && has(byLabel(rNone, /^analyze-tokens$/)[0].prompt, 'milestone_tokens.txt 가 없거나 비어 있습니다'), '')
    // a check that could not be made is said, not read as "fine" or as "wrong"
    const rUn = await run(fn, A, responder({ ...goodCfg, tokens: () => null, override: async c => /^milestone-token-/.test(c.label) ? null : undefined }))
    check('T: a check that could not be made is logged and asks nothing of the analyst', rUn.logs.some(l => has(l, '대조하지 못했습니다')) && byLabel(rUn, /^analyze-tokens$/).length === 0, '')
    // nothing derived -> the placeholder ladder has no real rungs to compare with
    const rPh = await run(fn, A, responder({ prior: { ...MT_PRIOR, stages: [] }, obs: () => mkObs() }))
    check('T: with no executable stage there is nothing to check', byLabel(rPh, /^milestone-token-check$/).length === 0, '')
  })
  await block('T2', async () => {
    // --- the emitted check command, executed. Stages: preloader, lk -> rungs preloader_entry, lk_entry.
    const wd = mktmp('ws')
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0], MT_STAGES[2]] }, obs: () => mkObs() }))
    const call = r.calls.find(c => c.label === 'milestone-token-check')
    check('T: the check command parses as bash and names the first stage rung', !!call && bashSyntax(call) === '' && has(call.prompt, "-v first='preloader_entry'"), call && (bashSyntax(call) || call.prompt.slice(0, 300)))
    const lines = o => o.stdout.split('\n').filter(Boolean)
    const o0 = sh(cmdOf(call), wd)
    check('T: no token file -> tokens_file=missing', lines(o0).join('|') === 'tokens_file=missing', o0.stdout + o0.stderr)
    W(path.join(wd, 'milestone_tokens.txt'), 'preloader\tfoo\nlk_entry\tbar\r\nshell\tS-BOOT #\nkernel_alive\tLinux version\tmemdump\nbare line for the surface\nmedium_up\t\n')
    const o1 = sh(cmdOf(call), wd)
    check('T: a stage named instead of its rung is "unknown"; the first rung has no token; a tab-less line is not a name; names past the target are fine',
      lines(o1).join('|') === 'tokens_file=present|unknown_rung=preloader|first_rung_token=no', o1.stdout + o1.stderr)
    W(path.join(wd, 'milestone_tokens.txt'), 'preloader_entry\tfoo\r\nlk_entry\tbar\nmedium_up\tx\nkernel_alive\tLinux version\tmemdump\nbare line\n')
    const o2 = sh(cmdOf(call), wd)
    check('T: a file that matches the ladder reports nothing unknown and the first rung has its token (CRLF tolerated)', lines(o2).join('|') === 'tokens_file=present|first_rung_token=yes', o2.stdout + o2.stderr)
    W(path.join(wd, 'milestone_tokens.txt'), 'preloader_entry\t\nlk_entry\tbar\nlk_entry\tbar2\n')
    const o3 = sh(cmdOf(call), wd)
    check('T: an empty token does not count for the first rung', lines(o3).join('|') === 'tokens_file=present|first_rung_token=no', o3.stdout + o3.stderr)
    W(path.join(wd, 'milestone_tokens.txt'), 'lk\ta\nlk\tb\nBL_2\tc\n')
    const o4 = sh(cmdOf(call), wd)
    check('T: an unknown name is reported once however often it appears', lines(o4).filter(x => x === 'unknown_rung=lk').length === 1 && has(o4.stdout, 'unknown_rung=BL_2'), o4.stdout)
  })

  // ---------------------------------------------------------------- P1: family files are handed over as absolute paths that open
  await block('P1', async () => {
    const cfg = { prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      obs: () => mkObs({ milestone: 'none', escalate_to_analyst: true }),
      supervisor: n => ({ route: n === 1 ? 'static-analyzer' : 'fault-classifier', prescribed_fixer: 'fixer-memory' }),
      classify: () => ({ category: 'mmc_partition_scan_failed', fixer_ranking: [{ fixer: 'fixer-storage', rank: 1 }, { fixer: 'fixer-kernel', rank: 2 }] }),
      fixer: { fixer: 'x', not_mine: true, no_new_change: false },
      plan: { present: true, derived: true, plan: { region_base: '0x2', region_size: 8192, console_size: 2048 } } }
    const r = await run(fn, { ...BASE_ARGS, plugin_dir: repo, runtime_round_cap: 2 }, responder(cfg))
    const pathsOf = (prompt, key) => { const m = new RegExp('^' + key + ': (.*)$', 'm').exec(prompt); return m ? m[1].split(', ') : [] }
    const sites = delegated(r).filter(c => c.agentType !== 'verifier' && c.label !== 'package')
    const bad = []
    for (const c of sites) for (const p of pathsOf(c.prompt, 'Family knowledge').concat(pathsOf(c.prompt, 'Runbook'))) {
      if (p !== '(none)' && !(path.isAbsolute(p) && fs.existsSync(p))) bad.push(c.label + ' -> ' + p)
    }
    check('P1: every path on the Family knowledge / Runbook lines of every delegated prompt (' + sites.length + ') is absolute and opens', sites.length >= 8 && bad.length === 0, bad.join(' | '))
    check('P1: the lines are not vacuous (the real mediatek profile names a table and a runbook)', pathsOf(sites[0].prompt, 'Family knowledge').some(p => p.startsWith(repo + '/knowledge/')) && pathsOf(sites[0].prompt, 'Runbook')[0].startsWith(repo + '/knowledge/'), sites[0].prompt.slice(0, 200))
    check('P1: family_kit.py itself still answers plugin-relative paths (the join is the pipeline\'s)', (KIT.knowledge || []).concat([KIT.runbook]).every(p => !path.isAbsolute(p)), JSON.stringify(KIT))
    const cls = byLabel(r, /^classify-1$/)[0], sup = byLabel(r, /^supervisor-1$/)[0], an = byLabel(r, /^analyze$/)[0], bd = byLabel(r, /^build$/)[0]
    const tables = ((/Knowledge tables: (.*?)\. Do not match/.exec(cls.prompt) || [])[1] || '').split(', ').filter(Boolean)
    check('P1: the classifier\'s knowledge tables are absolute and open (' + tables.length + ')', tables.length >= 4 && tables.every(p => path.isAbsolute(p) && fs.existsSync(p)), tables.join(' | '))
    const reg = (/Registry: (\S+) - only these/.exec(cls.prompt) || [])[1], reg2 = (/domains in (\S+) - read it/.exec(sup.prompt) || [])[1], prof = (/Profile hints: (\S+) /.exec(an.prompt) || [])[1]
    check('P1: the registry (classifier, supervisor) and the profile hints (analyst) are absolute and open', [reg, reg2, prof].every(p => p && path.isAbsolute(p) && fs.existsSync(p)), JSON.stringify([reg, reg2, prof]))
    const tpl = bd.prompt.match(/\/[^\s:]*\/(?:templates|examples)\/[A-Za-z0-9_.-]+\/?/g) || []
    check('P1: the machine-build prompt names its templates and the example as absolute, existing paths (' + tpl.length + ')', tpl.length >= 3 && tpl.every(p => p.startsWith(repo + '/') && fs.existsSync(p)), tpl.join(' | '))
    const rs = await run(fn, { ...BASE_ARGS, plugin_dir: repo + '/', runtime_round_cap: 1 }, responder({ ...cfg, obs: () => mkObs() }))
    check('P1: a plugin root given with a trailing slash does not double it', !/\/\//.test(pathsOf(byLabel(rs, /^analyze$/)[0].prompt, 'Runbook')[0]), pathsOf(byLabel(rs, /^analyze$/)[0].prompt, 'Runbook')[0])
  })

  // ---------------------------------------------------------------- P2: the architecture is derived, never defaulted
  await block('P2', async () => {
    const NOARCH = { ...BASE_ARGS, runtime_round_cap: 1 }; delete NOARCH.arch
    const DET = (arch, o = {}) => ({ arch, entry_signature: arch === 'arm32' ? 'gfh' : 'vector_table', basis: ['synthetic: header declares the entry', 'synthetic: second basis line'], confidence: 'cross_checked', exit_code: 0, ...o })
    const UNK = { arch: 'unknown', entry_signature: 'none', basis: ['synthetic: no header and no vector table'], confidence: 'unconfirmed', exit_code: 0 }
    const go = (args, cfg) => run(fn, args, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, ...cfg }))
    const labels = r => r.calls.map(c => c.label)
    const detCalls = r => byLabel(r, /^detect-arch$/)
    // (1) derived arm32: used (the stage looks AArch64, so only the derived arch can pick the mixed template), journaled with its basis
    const r1 = await go(NOARCH, { detect: DET('arm32'), prior: { ...MT_PRIOR, stages: [A64_STAGE] } })
    const an1 = byLabel(r1, /^analyze$/)[0], bd1 = byLabel(r1, /^build$/)[0], dec1 = byLabel(r1, /^arch-decision$/)[0]
    check('P2: an absent arch runs stage_map.py --detect-arch on the container, once, with the path as ONE argument', detCalls(r1).length === 1 && has(detCalls(r1)[0].prompt, "stage_map.py --detect-arch '/fw/pre.img'") && has(detCalls(r1)[0].prompt, 'detect_arch_exit='), detCalls(r1)[0] && detCalls(r1)[0].prompt)
    check('P2: ... before the analyst, and the analyst is handed the derived arch with its basis', labels(r1).indexOf('detect-arch') >= 0 && labels(r1).indexOf('detect-arch') < labels(r1).indexOf('analyze') && has(an1.prompt, 'arch=arm32') && has(an1.prompt, '--arch arm32 --profile mediatek') && has(an1.prompt, 'derived by stage_map.py --detect-arch') && has(an1.prompt, 'synthetic: header declares the entry'), an1.prompt.slice(0, 400))
    check('P2: the derived arm32 builds the mixed-arch machine (not the AArch64 template) and no BLOCKED_ARCH', has(bd1.prompt, 'STRUCTURE ONLY') && r1.result?.stop_reason !== 'BLOCKED_ARCH', bd1.prompt.slice(0, 300))
    check('P2: the decision is journaled with the signature and the basis lines', dec1 && has(dec1.prompt, 'journal.sh') && has(dec1.prompt, 'decision') && has(dec1.prompt, 'gfh') && has(dec1.prompt, 'synthetic: header declares the entry'), dec1 && dec1.prompt)
    // (2) derived arm64
    const r2 = await go(NOARCH, { detect: DET('arm64'), prior: { ...MT_PRIOR, stages: [A64_STAGE] } })
    check('P2: a derived arm64 passes --arch arm64 and builds the single-architecture machine', has(byLabel(r2, /^analyze$/)[0].prompt, '--arch arm64 --profile mediatek') && !has(byLabel(r2, /^build$/)[0].prompt, 'STRUCTURE ONLY'), '')
    // (3) unknown, and the stage map then succeeds: arm64 is kept, said to be provisional, never silent
    const r3 = await go(NOARCH, { detect: UNK, prior: { ...MT_PRIOR, stages: [A64_STAGE] } })
    const an3 = byLabel(r3, /^analyze$/)[0], dec3 = byLabel(r3, /^arch-decision$/)[0]
    check('P2: unknown + a successful stage map continues with arm64 - as PROVISIONAL, with the basis and the instruction not to switch', r3.result?.stop_reason !== 'BLOCKED_ARCH' && r3.calls.some(c => c.label === 'build') && has(an3.prompt, 'arm64 is PROVISIONAL') && has(an3.prompt, 'synthetic: no header and no vector table') && has(an3.prompt, 'do not switch to another'), an3.prompt.slice(an3.prompt.indexOf('Architecture:'), an3.prompt.indexOf('Architecture:') + 700))
    check('P2: ... and the journal says unknown, not "arm64"', dec3 && has(dec3.prompt, 'unknown') && has(dec3.prompt, 'synthetic: no header and no vector table') && !has(dec3.prompt, "'arm64 (도출"), dec3 && dec3.prompt)
    const kept3 = byLabel(r3, /^arch-provisional-kept$/)[0]
    check('P2: ... and once the stage map succeeded the journal says arm64 stayed provisional (a working guess is not read as a derivation)', kept3 && has(kept3.prompt, 'decision') && has(kept3.prompt, 'arm64 임시 유지') && byLabel(r1, /^arch-provisional-kept$/).length === 0, kept3 && kept3.prompt)
    check('P2: ... and the log says out loud that the architecture was not derived', r3.logs.some(l => has(l, '아키텍처를 도출하지 못했습니다') && has(l, 'synthetic: no header and no vector table')), r3.logs.join('\n'))
    // (4)(5)(6) unknown, and the guess did not carry the derivation: BLOCKED_ARCH naming the basis, before any build
    const checkStop = (name, r, wantWhy) => {
      const d = r.result?.detail
      check('P2: unknown + ' + name + ' -> BLOCKED_ARCH that names the detect-arch basis (never BLOCKED_CARVE), nothing is built', r.result?.stop_reason === 'BLOCKED_ARCH' && has(d, 'synthetic: no header and no vector table') && has(d, 'arm64 로 임시') && has(d, wantWhy) && !r.calls.some(c => c.label === 'build' || c.label === 'qemu-tree-reset'), JSON.stringify(r.result))
      check('P2: ... recorded as a blocker row, and the note says an explicit arch resumes it', r.calls.some(c => c.label === 'record-blocker' && has(c.prompt, 'code=BLOCKED_ARCH') && has(c.prompt, 'synthetic: no header')) && has(d, 'arch 입력으로'), '')
    }
    checkStop('no entry signature (arch_supported=false)', await go(NOARCH, { detect: UNK, prior: { ...MT_PRIOR, arch_supported: false, stages: [] } }), '진입 시그니처')
    checkStop('a carve verdict', await go(NOARCH, { detect: UNK, prior: { ...MT_PRIOR, carve_is_full: false, stages: [A64_STAGE] } }), 'carve 판정')
    checkStop('an empty stage map', await go(NOARCH, { detect: UNK, prior: { ...MT_PRIOR, stages: [] } }), '스테이지 지도가 비어')
    checkStop('no analyst answer at all (nothing shows the stage map succeeded)', await go(NOARCH, { detect: UNK, override: async c => (c.label === 'analyze' ? null : undefined) }), '확인할 수 없습니다')
    // (7) a resolved arch keeps the old verdicts: a carve is a carve
    const r7 = await go(NOARCH, { detect: DET('arm64'), prior: { ...MT_PRIOR, carve_is_full: false, stages: [A64_STAGE] } })
    check('P2: with a derived arch a carve verdict stays BLOCKED_CARVE', r7.result?.stop_reason === 'BLOCKED_CARVE', JSON.stringify(r7.result))
    // (8) an explicit arch wins, is journaled as given, and nothing is derived
    const r8 = await go({ ...BASE_ARGS, runtime_round_cap: 1 }, { detect: DET('arm64') })
    check('P2: an explicit arch is used as given: no detect-arch call, journaled as an input', detCalls(r8).length === 0 && has(byLabel(r8, /^analyze$/)[0].prompt, '--arch arm32') && has(byLabel(r8, /^analyze$/)[0].prompt, 'was given as an input') && has((byLabel(r8, /^arch-decision$/)[0] || {}).prompt, '입력으로 지정') && byLabel(r8, /^arch-provisional-kept$/).length === 0, labels(r8).slice(0, 12).join(' '))
    // (9) auto / unknown / an unrecognised value all mean "derive"
    for (const v of ['auto', 'unknown', 'AUTO', 'x86']) {
      const r = await go({ ...NOARCH, arch: v }, { detect: DET('arm32') })
      check('P2: arch input "' + v + '" is derived, not taken', detCalls(r).length === 1 && has(byLabel(r, /^analyze$/)[0].prompt, '--arch arm32') && (v !== 'x86' || r.logs.some(l => has(l, '"x86"') && has(l, '쓰지 않고 도출'))), labels(r).slice(0, 10).join(' '))
    }
    // (10) a failed or senseless detection is "unknown", with its own reason in the basis
    const rx = await go(NOARCH, { detect: { exit_code: 2 } })
    check('P2: detect-arch exit 2 (unreadable image) is unknown with that reason, never a default', has(byLabel(rx, /^analyze$/)[0].prompt, 'arm64 is PROVISIONAL') && has(byLabel(rx, /^analyze$/)[0].prompt, '종료코드 2'), byLabel(rx, /^analyze$/)[0].prompt.slice(0, 300))
    const rn = await go(NOARCH, { detect: null })
    check('P2: no detect-arch answer at all is unknown with that reason', has(byLabel(rn, /^analyze$/)[0].prompt, 'arm64 is PROVISIONAL') && has(byLabel(rn, /^analyze$/)[0].prompt, '결과를 얻지 못했습니다'), '')
    const rw = await go(NOARCH, { detect: DET('riscv') })
    check('P2: an answer that is not arm32 / arm64 / unknown is unknown', has(byLabel(rw, /^analyze$/)[0].prompt, 'arm64 is PROVISIONAL') && has(byLabel(rw, /^analyze$/)[0].prompt, 'riscv'), '')
    check('P2: session-open does not claim an architecture it has not derived', has(byLabel(r1, /^session-open$/)[0].prompt, 'arch=auto') && !has(byLabel(r1, /^session-open$/)[0].prompt, 'arch=arm64'), byLabel(r1, /^session-open$/)[0].prompt.slice(0, 200))
  })

  // ---------------------------------------------------------------- P3: the kernel assets are staged by the pipeline, before the analyst
  await block('P3', async () => {
    const go = (args, cfg) => run(fn, args, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, ...cfg }))
    const labels = r => r.calls.map(c => c.label)
    const A2 = { ...BASE_ARGS, runtime_round_cap: 1 }
    const r1 = await go(A2, {})
    const st = byLabel(r1, /^stage-assets$/), an = byLabel(r1, /^analyze$/)[0]
    check('P3: a default (F2) run stages the kernel assets with extract_boot_assets.sh, once, before the analyst', st.length === 1 && labels(r1).indexOf('stage-assets') < labels(r1).indexOf('analyze') && has(st[0].prompt, 'scripts/extract_boot_assets.sh') && has(st[0].prompt, '02_unpacked'), st[0] && st[0].prompt.slice(0, 300))
    check('P3: the analyst is told what was staged and that nobody has to extract anything', has(an.prompt, 'staged from 02_unpacked/boot.img by scripts/extract_boot_assets.sh (Image yes, dtb yes, initrd yes, super no)') && has(an.prompt, 'The PIPELINE staged them') && has(an.prompt, 'never tell the user to run that script') && !has(an.prompt, 'if already staged'), an.prompt.slice(an.prompt.indexOf('Boot assets'), an.prompt.indexOf('Boot assets') + 500))
    const dec = byLabel(r1, /^assets-decision$/)[0]
    check('P3: the staging result is journaled', dec && has(dec.prompt, 'journal.sh') && has(dec.prompt, '커널 자산 적재') && has(dec.prompt, 'staged from 02_unpacked/boot.img'), dec && dec.prompt)
    check('P3: staged assets are not a blocker (assets_ok true / null)', r1.result?.stop_reason !== 'BLOCKED_ASSET', JSON.stringify(r1.result?.stop_reason))
    // F1: nothing to stage
    const rf = await go({ ...A2, target: 'F1' }, {})
    check('P3: F1 stages nothing and says why', byLabel(rf, /^stage-assets$/).length === 0 && has(byLabel(rf, /^analyze$/)[0].prompt, 'not staged: the target is F1'), '')
    // the package truly lacks them after staging -> BLOCKED_ASSET, with what staging did
    const rb = await go(A2, { assets: { staging: 'no_boot_img', exit_code: null, image: false, dtb: false, initrd: false, super: false }, prior: { ...MT_PRIOR, assets_ok: false, stages: [MT_STAGES[0]] } })
    check('P3: assets absent AFTER staging -> BLOCKED_ASSET that reports the staging result, before any build', rb.result?.stop_reason === 'BLOCKED_ASSET' && has(rb.result?.detail, '적재한 뒤에도') && has(rb.result?.detail, 'NOT staged: the package has no 02_unpacked/boot.img') && !rb.calls.some(c => c.label === 'build'), JSON.stringify(rb.result))
    check('P3: ... and its note no longer asks a person to extract anything', has(rb.result?.note, '파이프라인이 02_unpacked 에서 적재') && !has(rb.result?.note, '자산을 확보한 뒤'), rb.result?.note)
    const rfail = await go(A2, { assets: { staging: 'failed', exit_code: 7, image: false, dtb: false, initrd: false, super: false, log: '/wd/08_docs/assets_staging.txt' }, prior: { ...MT_PRIOR, assets_ok: false, stages: [MT_STAGES[0]] } })
    check('P3: a failed staging is reported with its exit code and log', rfail.result?.stop_reason === 'BLOCKED_ASSET' && has(rfail.result?.detail, 'staging FAILED (exit 7; log /wd/08_docs/assets_staging.txt)'), JSON.stringify(rfail.result))
    const rnone = await go(A2, { assets: null })
    check('P3: no staging answer is warned about and the analyst still judges the assets itself', rnone.logs.some(l => has(l, '적재 결과를 얻지 못했습니다')) && has(byLabel(rnone, /^analyze$/)[0].prompt, 'could not report the staging result'), '')
    const rpar = await go(A2, { assets: { staging: 'partial', exit_code: 4, image: true, dtb: true, initrd: true, super: false, log: '/wd/08_docs/assets_staging.txt' } })
    check('P3: a super that could not be unpacked is a PARTIAL staging (the kernel side is there) - told to the analyst, not a blocker by itself', has(byLabel(rpar, /^analyze$/)[0].prompt, 'staged PARTIALLY') && has(byLabel(rpar, /^analyze$/)[0].prompt, 'Image yes') && rpar.result?.stop_reason !== 'BLOCKED_ASSET', byLabel(rpar, /^analyze$/)[0].prompt.slice(byLabel(rpar, /^analyze$/)[0].prompt.indexOf('Boot assets'), byLabel(rpar, /^analyze$/)[0].prompt.indexOf('Boot assets') + 300))
    const rsum = await go(A2, { assets: { staging: 'staged', exit_code: 0, image: true, dtb: false, initrd: true, super: true, summary: 'assets: image=1 dtb=0 initrd=1 super=sparse' } })
    check('P3: the script\'s own summary line reaches the analyst (a sparse super that was not converted is visible)', has(byLabel(rsum, /^analyze$/)[0].prompt, 'script: assets: image=1 dtb=0 initrd=1 super=sparse'), '')
  })

  // ---------------------------------------------------------------- X8: the staging command, executed (stand-in script, then the real one)
  await block('X8', async () => {
    const STAND = '#!/usr/bin/env bash\necho "$# $1|$2|$3|$4" >> "$1/calls.txt"\nif [ -n "$FAKE_FAIL" ]; then echo boom; exit 7; fi\nmkdir -p "$1/fw"; printf K > "$1/fw/Image"; printf D > "$1/fw/board.dtb"\nif [ -n "$3" ]; then printf S > "$1/fw/super.img"; fi\necho "assets: image=1 dtb=1 initrd=0 super=raw"\nexit ${FAKE_EXIT:-0}\n'
    const plug = fakePlugin({ 'extract_boot_assets.sh': STAND })
    const wd = mktmp('ws')
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: plug, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    const call = r.calls.find(c => c.label === 'stage-assets')
    check('P3: the staging command parses as bash', !!call && bashSyntax(call) === '', call && bashSyntax(call))
    const kv = o => Object.fromEntries(o.stdout.split('\n').filter(l => l.includes('=')).map(l => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]))
    const calls = () => (fs.existsSync(path.join(wd, 'calls.txt')) ? fs.readFileSync(path.join(wd, 'calls.txt'), 'utf8').split('\n').filter(Boolean) : [])
    const boot = path.join(wd, '02_unpacked', 'boot.img')
    const o0 = sh(cmdOf(call), wd)
    check('P3: no boot.img in 02_unpacked -> assets_staging=no_boot_img and the script is not called', kv(o0).assets_staging === 'no_boot_img' && calls().length === 0 && kv(o0).staged_image === 'no', o0.stdout + o0.stderr)
    W(boot, 'BOOT'); W(path.join(wd, '02_unpacked', 'super.img'), 'SUPER'); W(path.join(wd, '02_unpacked', 'x.dtb'), 'DTB')
    const o1 = sh(cmdOf(call), wd), k1 = kv(o1)
    check('P3: boot.img + super + dtb -> the script gets <workdir> <boot.img> <super> <dtb>, and the result is reported', k1.assets_staging === 'staged' && k1.assets_exit === '0' && calls().length === 1 && calls()[0] === ['4 ' + wd, boot, path.join(wd, '02_unpacked', 'super.img'), path.join(wd, '02_unpacked', 'x.dtb')].join('|') && k1.staged_image === 'yes' && k1.staged_dtb === 'yes' && k1.staged_super === 'yes' && k1.staged_initrd === 'no', o1.stdout + o1.stderr + JSON.stringify(calls()))
    check('P3: the unpack output is kept in 08_docs/assets_staging.txt, and the script\'s own last line is relayed', fs.existsSync(path.join(wd, '08_docs', 'assets_staging.txt')) && k1.staging_log === path.join(wd, '08_docs', 'assets_staging.txt') && k1.script_summary === 'assets: image=1 dtb=1 initrd=0 super=raw', JSON.stringify(k1))
    const o2 = sh(cmdOf(call), wd)
    check('P3: it is run every time (the script is the idempotent one): a second run stages again and still reports', kv(o2).assets_staging === 'staged' && calls().length === 2 && kv(o2).staged_image === 'yes', o2.stdout + o2.stderr)
    fs.rmSync(path.join(wd, '02_unpacked', 'super.img')); fs.rmSync(path.join(wd, '02_unpacked', 'x.dtb'))
    W(path.join(wd, '02_unpacked', 'super.img.lz4'), 'LZ4')
    const o4 = sh(cmdOf(call), wd)
    check('P3: a super.img.lz4 is handed over as the super; a missing dtb is an empty argument', calls().length === 3 && calls()[2].endsWith('|' + path.join(wd, '02_unpacked', 'super.img.lz4') + '|') && kv(o4).super_source === path.join(wd, '02_unpacked', 'super.img.lz4'), JSON.stringify(calls()))
    fs.rmSync(path.join(wd, '02_unpacked', 'super.img.lz4'))
    const o6 = sh(cmdOf(call), wd)
    check('P3: neither super nor dtb -> two empty arguments, and super_source says none', calls().length === 4 && calls()[3].endsWith('||') && kv(o6).super_source === 'none', JSON.stringify(calls()))
    const o5 = sh(cmdOf(call), wd, { FAKE_FAIL: '1' }), k5 = kv(o5)
    check('P3: a failing script -> assets_staging=failed with its exit code and the log tail on stderr', k5.assets_staging === 'failed' && k5.assets_exit === '7' && has(o5.stderr, 'boom'), o5.stdout + o5.stderr)
    const o7 = sh(cmdOf(call), wd, { FAKE_EXIT: '4' }), k7 = kv(o7)
    check('P3: exit 4 (the super could not be unpacked, the boot side is staged) -> partial, not failed', k7.assets_staging === 'partial' && k7.assets_exit === '4' && k7.staged_image === 'yes', o7.stdout + o7.stderr)
  })
  await block('R3', async () => {
    // the emitted staging command against the REAL extract_boot_assets.sh, on a synthetic Android boot image (header v0, python fallback)
    const wd = mktmp('ws')
    const ps = 4096, kernel = Buffer.from('synthetic-kernel-bytes-'.padEnd(64, 'x'))
    const hdr = Buffer.alloc(ps); hdr.write('ANDROID!', 0, 'latin1'); hdr.writeUInt32LE(kernel.length, 0x08); hdr.writeUInt32LE(0, 0x10); hdr.writeUInt32LE(ps, 0x24); hdr.writeUInt32LE(0, 0x28)
    fs.mkdirSync(path.join(wd, '02_unpacked'), { recursive: true })
    fs.writeFileSync(path.join(wd, '02_unpacked', 'boot.img'), Buffer.concat([hdr, kernel, Buffer.alloc(ps - kernel.length)]))
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, plugin_dir: repo, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    const call = r.calls.find(c => c.label === 'stage-assets')
    const o = sh(cmdOf(call), wd, { UNPACK_BOOTIMG: '/nonexistent/unpack_bootimg', PYTHONDONTWRITEBYTECODE: '1' })
    check('R: the emitted staging command, run against the real extract_boot_assets.sh, stages the kernel from a boot image', has(o.stdout, 'assets_staging=staged') && has(o.stdout, 'staged_image=yes') && fs.existsSync(path.join(wd, 'fw', 'Image')) && fs.readFileSync(path.join(wd, 'fw', 'Image')).equals(kernel), o.stdout + o.stderr)
    check('R: the real script\'s own last line is relayed', has(o.stdout, 'script_summary=assets: image=1'), o.stdout)
    const o2 = sh(cmdOf(call), wd, { UNPACK_BOOTIMG: '/nonexistent/unpack_bootimg' })
    check('R: a second run over the same workspace stages again without harm (the script is idempotent)', has(o2.stdout, 'assets_staging=staged') && fs.readFileSync(path.join(wd, 'fw', 'Image')).equals(kernel), o2.stdout + o2.stderr)
    // a file that is not an Android boot image: the script says so (exit 3), the pipeline reports failed and keeps fw/ as it was
    W(path.join(wd, '02_unpacked', 'boot.img'), 'this is not a boot image'.padEnd(8192, 'x'))
    const o3 = sh(cmdOf(call), wd, { UNPACK_BOOTIMG: '/nonexistent/unpack_bootimg' })
    check('R: a boot.img that is not one -> failed with the script\'s exit 3, and the earlier fw/Image is kept', has(o3.stdout, 'assets_staging=failed') && has(o3.stdout, 'assets_exit=3') && fs.readFileSync(path.join(wd, 'fw', 'Image')).equals(kernel), o3.stdout + o3.stderr)
  })

  await block('R4', async () => {
    // the emitted detect-arch command against the REAL stage_map.py, on synthetic images (no firmware bytes), and
    // what the pipeline then does with the real answers
    const wd = mktmp('ws')
    if (!fs.readFileSync(path.join(repo, 'scripts', 'stage_map.py'), 'utf8').includes('--detect-arch')) {
      out.push('NOTE R4: scripts/stage_map.py has no --detect-arch - the seam with the real script was not checked')
      return
    }
    const w32 = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n >>> 0); return b }
    const stub = Buffer.concat([0x14000001, 0x10000000, 0xD5384241, 0xD51EC000].map(w32))
    const plain = n => Buffer.concat(Array.from({ length: n / 4 }, () => w32(0xA9BF7BFD)))
    const a64 = path.join(wd, "pre loader's a64.bin"), noise = path.join(wd, 'noise.bin'), nothing = path.join(wd, "no such 'file'.bin")
    fs.writeFileSync(a64, Buffer.concat([stub, plain(0x8000 - 16), stub, plain(0x8000 - 16)]))
    fs.writeFileSync(noise, Buffer.alloc(4096, 0x78))
    const mkArgs = file => { const a = { ...BASE_ARGS, workdir: wd, plugin_dir: repo, bootloader_path: file, runtime_round_cap: 1 }; delete a.arch; return a }
    const cfgOf = det => ({ detect: det, prior: { ...MT_PRIOR, stages: [A64_STAGE] }, obs: () => mkObs() })
    const emitted = async file => cmdOf((await run(fn, mkArgs(file), responder(cfgOf(undefined)))).calls.find(c => c.label === 'detect-arch'))
    const exec = async file => { const o = sh(await emitted(file), wd, { PYTHONDONTWRITEBYTECODE: '1' }); const j = o.stdout.split('\n').find(l => l.startsWith('{')); return { o, json: j ? JSON.parse(j) : null } }
    const A = await exec(a64), N = await exec(noise), X = await exec(nothing)
    check('R: the real --detect-arch answers the contract through the emitted command (a path with a space and a quote is ONE argument)', A.json && ['arm32', 'arm64', 'unknown'].includes(A.json.arch) && typeof A.json.entry_signature === 'string' && Array.isArray(A.json.basis) && A.json.basis.length > 0 && ['derived', 'cross_checked', 'unconfirmed'].includes(A.json.confidence) && has(A.o.stdout, 'detect_arch_exit=0'), A.o.stdout + A.o.stderr)
    check('R: a synthetic AArch64 start-up stub reads as arm64; noise reads as unknown with exit 0 (unknown is an answer, not a failure)', A.json && A.json.arch === 'arm64' && N.json && N.json.arch === 'unknown' && has(N.o.stdout, 'detect_arch_exit=0'), JSON.stringify([A.json && A.json.arch, N.json && N.json.arch]))
    check('R: an unreadable file prints no JSON and the command reports exit 2', X.json === null && has(X.o.stdout, 'detect_arch_exit=2'), X.o.stdout + X.o.stderr)
    // the real answers, relayed the way the agent would relay them, drive the pipeline
    const rA = await run(fn, mkArgs(a64), responder(cfgOf({ ...A.json, exit_code: 0 })))
    check('R: the real arm64 answer is used (--arch arm64, no provisional note)', has(byLabel(rA, /^analyze$/)[0].prompt, '--arch arm64 --profile mediatek') && !has(byLabel(rA, /^analyze$/)[0].prompt, 'PROVISIONAL'), '')
    const rN = await run(fn, mkArgs(noise), responder(cfgOf({ ...N.json, exit_code: 0 })))
    check('R: the real "unknown" answer is provisional, carries the real basis, and the stage map decides', has(byLabel(rN, /^analyze$/)[0].prompt, 'arm64 is PROVISIONAL') && has(byLabel(rN, /^analyze$/)[0].prompt, N.json.basis[N.json.basis.length - 1].slice(0, 20)) && rN.calls.some(c => c.label === 'build'), byLabel(rN, /^analyze$/)[0].prompt.slice(0, 200))
    const rX = await run(fn, mkArgs(nothing), responder({ ...cfgOf({ exit_code: 2 }), prior: { ...MT_PRIOR, arch_supported: false, stages: [] } }))
    check('R: an unreadable container with no stage map -> BLOCKED_ARCH naming the exit', rX.result?.stop_reason === 'BLOCKED_ARCH' && has(rX.result?.detail, '종료코드 2'), JSON.stringify(rX.result))
  })

  // ---------------------------------------------------------------- P4: a resumed workspace numbers its rounds on
  await block('P4', async () => {
    const seen = []
    const mk = (base, cap, extra) => run(fn, { ...BASE_ARGS, runtime_round_cap: cap }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] },
      roundBase: base, obs: n => { seen.push(n); return mkObs({ milestone: 'none' }) }, ...extra }))
    const runs = r => r.calls.filter(c => /^run-\d+$/.test(c.label)).map(c => c.label)
    const r1 = await mk({ last_round: 5, rounds_jsonl: 5, logs: 4 }, 2)
    check('P4: a workspace that holds rounds up to 5 continues at run-6 (nothing earlier is overwritten)', JSON.stringify(runs(r1)) === JSON.stringify(['run-6', 'run-7']), runs(r1).join(','))
    check('P4: the runtime cap counts THIS invocation\'s rounds (2), not the absolute number', r1.result?.stop_reason === 'RUNTIME_ROUND_CAP' && r1.result?.rounds_this_invocation === 2 && r1.result?.rounds_run === 7 && r1.result?.round_start === 6, JSON.stringify(r1.result && [r1.result.stop_reason, r1.result.rounds_this_invocation, r1.result.rounds_run, r1.result.round_start]))
    const rb = byLabel(r1, /^round-base-decision$/)[0]
    check('P4: the resume is logged and journaled with the reason', r1.logs.some(l => has(l, '재개') && has(l, '회차 6 부터')) && rb && has(rb.prompt, 'journal.sh') && has(rb.prompt, '6 부터 이어서') && has(rb.prompt, '덮고'), rb && rb.prompt)
    check('P4: the number is read once per invocation, before the first round', byLabel(r1, /^round-base$/).length === 1 && r1.calls.findIndex(c => c.label === 'round-base') < r1.calls.findIndex(c => c.label === 'run-6'), r1.calls.map(c => c.label).join(' '))
    const r0 = await mk({ last_round: 0, rounds_jsonl: 0, logs: 0 }, 2)
    check('P4: a fresh workspace starts at run-1 and journals no resume', JSON.stringify(runs(r0)) === JSON.stringify(['run-1', 'run-2']) && byLabel(r0, /^round-base-decision$/).length === 0 && r0.result?.round_start === 1, runs(r0).join(','))
    const rn = await mk(null, 1)
    check('P4: an unreadable round number is warned about (earlier logs may be overwritten) and starts at 1', JSON.stringify(runs(rn)) === JSON.stringify(['run-1']) && rn.logs.some(l => has(l, '마지막 회차 번호를 읽지 못했습니다')), rn.logs.join('\n'))
    const rnl = await mk({ last_round: null }, 1)
    check('P4: a null last_round is "could not read it", not round 0', JSON.stringify(runs(rnl)) === JSON.stringify(['run-1']) && rnl.logs.some(l => has(l, '마지막 회차 번호를 읽지 못했습니다')), rnl.logs.join('\n'))
    const rz = await mk({ last_round: 9004 }, 1)
    check('P4: a number in the negative-test range is not a round number', JSON.stringify(runs(rz)) === JSON.stringify(['run-1']), runs(rz).join(','))
    // an input-starved round is re-run under the same number and does not eat the cap
    let calls = 0
    const rs = await run(fn, { ...BASE_ARGS, runtime_round_cap: 2 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, roundBase: { last_round: 3 },
      obs: n => { calls++; return mkObs({ milestone: 'none', input_starved: calls === 1, rx_polls: 10 }) } }))
    check('P4: a starved round is repeated under its own number and the cap still counts two real rounds', JSON.stringify(runs(rs)) === JSON.stringify(['run-4', 'run-4', 'run-5']) && rs.result?.rounds_this_invocation === 2, runs(rs).join(',') + ' ' + JSON.stringify(rs.result && rs.result.rounds_this_invocation))
  })
  await block('X9', async () => {
    // the emitted round-base command, executed against a workspace made by the REAL record.py and real log names
    const wd = mktmp('ws')
    const r = await run(fn, { ...BASE_ARGS, workdir: wd, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    const call = r.calls.find(c => c.label === 'round-base')
    check('P4: the round-base command parses as bash', !!call && bashSyntax(call) === '', call && bashSyntax(call))
    const kv = o => Object.fromEntries(o.stdout.split('\n').filter(l => l.includes('=')).map(l => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]))
    const o0 = sh(cmdOf(call), wd)
    check('P4: an empty workspace is round 0', kv(o0).last_round === '0' && kv(o0).rounds_jsonl === '0' && kv(o0).logs === '0', o0.stdout + o0.stderr)
    const rec = n => spawnSync('python3', [path.join(repo, 'scripts', 'record.py'), wd, 'round', 'round=' + n, 'goal=x', 'category=c'], { encoding: 'utf8', env: { ...process.env, PYTHONDONTWRITEBYTECODE: '1' } })
    ;[1, 2, 4, 9001].forEach(rec)
    const o1 = sh(cmdOf(call), wd)
    check('P4: rows written by the real record.py: the highest below 9000 (the negative round 9001 is not a round)', kv(o1).rounds_jsonl === '4' && kv(o1).last_round === '4', o1.stdout + o1.stderr)
    for (const f of ['console_5.txt', 'kernel_5.log', 'host_5.txt', 'run_5.summary.txt', 'origin_5.txt', 'console_9001.txt', 'avb_negative.txt', 'qemu_negative.stderr.txt', 'memdump_scan_3.json']) W(path.join(wd, '07_logs', f), 'x')
    const o2 = sh(cmdOf(call), wd)
    check('P4: a round that left logs but no row (it died before it was recorded) still counts: logs 5 beats rows 4', kv(o2).logs === '5' && kv(o2).rounds_jsonl === '4' && kv(o2).last_round === '5', o2.stdout + o2.stderr)
    W(path.join(wd, '07_logs', 'console_8999.txt'), 'x'); W(path.join(wd, '07_logs', 'console_9000.txt'), 'x')
    const o3 = sh(cmdOf(call), wd)
    check('P4: 8999 is a round, 9000 and above are the negative range', kv(o3).logs === '8999' && kv(o3).last_round === '8999', o3.stdout + o3.stderr)
    fs.rmSync(path.join(wd, '07_logs'), { recursive: true })
    const o4 = sh(cmdOf(call), wd)
    check('P4: rounds.jsonl alone is enough', kv(o4).last_round === '4' && kv(o4).logs === '0', o4.stdout + o4.stderr)
    const ws2 = mktmp('ws'); W(path.join(ws2, '07_logs', 'console_7.txt'), 'x')
    const o5 = sh(cmdOf(call).split(wd).join(ws2), ws2)
    check('P4: logs alone are enough', kv(o5).last_round === '7' && kv(o5).rounds_jsonl === '0', o5.stdout + o5.stderr)
  })

  // ---------------------------------------------------------------- P5: the observation names its own log files
  await block('P5', async () => {
    const planOn = { present: true, derived: true, plan: { region_base: '0x1', region_size: 4096, console_size: 1024, source: 'lk_log', evidence: 'e' } }
    const base = { prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, plan: planOn, supervisor: () => ({ route: 'fault-classifier' }),
      classify: () => ({ category: 'mmc_partition_scan_failed', fixer_ranking: [{ fixer: 'fixer-storage', rank: 1 }] }), fixer: { fixer: 'x', not_mine: true, no_new_change: false } }
    const obsP = o => () => mkObs({ milestone: 'none', escalate_to_analyst: true, ...o })
    const sitesOf = r => ({ supervisor: byLabel(r, /^supervisor-1$/)[0], classifier: byLabel(r, /^classify-1$/)[0], analyst: byLabel(r, /^escalate-1$/)[0] })
    // a null in the observation is an answer: this round wrote no kernel log, and no path is invented for it
    const rNull = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base, obs: obsP({ kernel_log: null, host_log: null }) }))
    const sn = sitesOf(rNull)
    check('P5: observation kernel_log=null with the channel on -> "none", no kernel_1.log path is invented (supervisor, classifier, analyst)', Object.values(sn).every(c => c && has(c.prompt, 'kernel log: none') && has(c.prompt, 'kernel_log is null') && !has(c.prompt, 'kernel_1.log')), JSON.stringify(Object.entries(sn).map(([k, c]) => [k, c && has(c.prompt, 'kernel log: none')])))
    check('P5: host_log=null names no host log either', Object.values(sn).every(c => c && !has(c.prompt, 'host log:') && !has(c.prompt, 'host_1.txt')), '')
    // paths in the observation win - also for a host log the channel counters do not count
    const rP = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base, obs: obsP({ channels: { uart_bytes: 4, kernel_lines: 5, host_lines: 0 }, kernel_log: '/elsewhere/k.log', host_log: '/elsewhere/h.txt' }) }))
    const sp = sitesOf(rP)
    check('P5: kernel_log / host_log paths carried by the observation are the ones named, in all three prompts, with the field named', Object.values(sp).every(c => c && has(c.prompt, 'kernel log: /elsewhere/k.log') && has(c.prompt, 'host log: /elsewhere/h.txt') && has(c.prompt, 'observation.json field kernel_log') && has(c.prompt, 'observation.json field host_log') && !has(c.prompt, 'kernel_1.log')), JSON.stringify(Object.entries(sp).map(([k, c]) => [k, c && c.prompt.slice(c.prompt.indexOf('kernel log'), c.prompt.indexOf('kernel log') + 120)])))
    // an observation without the keys (an older run_round.sh) keeps the per-round default
    const rOld = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ ...base, obs: obsP({ channels: { uart_bytes: 4, kernel_lines: 9, host_lines: 2 } }) }))
    check('P5: no kernel_log / host_log key in the observation -> the per-round default paths (fallback kept)', Object.values(sitesOf(rOld)).every(c => c && has(c.prompt, 'kernel log: /wd/07_logs/kernel_1.log') && has(c.prompt, 'host log: /wd/07_logs/host_1.txt')), '')
    const sv = sn.supervisor, cl = sn.classifier
    check('P5: supervisor and classifier are told where the files are listed (observation.json: kernel_log, host_log)', has(sv.prompt, 'named in observation.json as kernel_log and host_log') && has(cl.prompt, 'named in observation.json as kernel_log and host_log'), '')
    check('P5: the run relay is told to relay a null as null', has(byLabel(rNull, /^run-1$/)[0].prompt, 'relay a null as null'), '')
    const schema = /const RUN_SCHEMA = \{([\s\S]*?)\n\}\n/.exec(fn.source)[1]
    check('P5: RUN_SCHEMA carries kernel_log and host_log as path-or-null', /^\s{4}kernel_log: \{ type: \['string', 'null'\] \}/m.test(schema) && /^\s{4}host_log: \{ type: \['string', 'null'\] \}/m.test(schema), '')
  })

  // ---------------------------------------------------------------- P6 / P7 / P9: analyst and build prompt rules
  await block('P6', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    const an = byLabel(r, /^analyze$/)[0].prompt
    check('P6: the analyst is told to write <workdir>/kernel_task_regex.txt (first non-empty line, first capture group = the task)', has(an, '/wd/kernel_task_regex.txt') && has(an, 'first\n   non-empty line is ONE regular expression') && has(an, 'first\n   capture group is the task name'), an.slice(an.indexOf('The scan accepts'), an.indexOf('The scan accepts') + 700))
    check('P6: it is told NOT to set an environment variable (and the identifier is not offered as a knob)', has(an, 'Do NOT set an\n   environment variable') && !has(an, 'KERNEL_TASK_REGEX'), '')
    check('P6: no delegated prompt tells anyone to set KERNEL_TASK_REGEX', !delegated(r).some(c => has(c.prompt, 'KERNEL_TASK_REGEX')), '')
  })
  await block('P7', async () => {
    const r = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs({ escalate_to_analyst: true }) }))
    const esc = byLabel(r, /^escalate-1$/)[0].prompt
    check('P7: the owning-fixer column allows the six fixers or the literal word build (K6)', has(esc, 'one of the six fixer names (fixer-memory, fixer-el3, fixer-bootflow, fixer-secureboot, fixer-storage, fixer-kernel) or the literal word build'), esc.slice(esc.indexOf('The owning-fixer'), esc.indexOf('The owning-fixer') + 400))
    check('P7: build is explained as a build-layer row that no fixer can reach', has(esc, 'build-layer row') && has(esc, 'no fixer can reach'), '')
    check('P7: the old "must be one of <fixers>" rule that excluded build is gone', !has(esc, 'Owning fixer must be one of'), '')
  })
  await block('P9', async () => {
    const mixed = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs() }))
    const single = await run(fn, { ...BASE_ARGS, soc_family: 'exynos', arch: 'arm64', target: 'F1', runtime_round_cap: 1 }, responder({ family: 'exynos', prior: { ...MT_PRIOR, bl_surface: 'shell', stages: [A64_STAGE] }, obs: () => mkObs() }))
    const reb = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ prior: { ...MT_PRIOR, stages: [MT_STAGES[0]] }, obs: () => mkObs(),
      supervisor: () => ({ route: 'rebuild', layer: 'build', build_change: { change_key: 'entry-pc', change: 'enter at the derived entry', reason: 'wrong premise' } }) }))
    const READ = 'READ FIRST. Before you write or change anything, open every file named on the "Family knowledge:"'
    for (const [name, r, label] of [['mixed-arch', mixed, /^build$/], ['single-arch', single, /^build$/], ['rebuild', reb, /^rebuild-1$/]]) {
      const b = byLabel(r, label)[0]
      check('P9: the ' + name + ' machine-build prompt tells the agent to read the Family knowledge files and the Runbook before it acts', b && has(b.prompt, READ) && has(b.prompt, 'and "Runbook:" lines above') && b.prompt.indexOf('READ FIRST') < b.prompt.indexOf('1. Record the phase') && b.prompt.indexOf('Family knowledge:') < b.prompt.indexOf('READ FIRST'), b && b.prompt.slice(0, 500))
    }
    check('P9: ... saying they hold shapes and order, never values', has(byLabel(mixed, /^build$/)[0].prompt, 'never values') && has(byLabel(mixed, /^build$/)[0].prompt, "come only from STATIC.md and /wd/stage_map.json"), '')
  })

  // ---------------------------------------------------------------- P8: BLOCKED_KO has an emitter
  await block('P8', async () => {
    const go = (args, sd) => run(fn, args, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, stages: [MT_STAGES[0]], storage_driver: sd } }))
    const absent = { form: 'absent', evidence: 'synthetic: no vendor module, no driver strings in the kernel image' }
    const r = await go({ ...BASE_ARGS, runtime_round_cap: 1 }, absent)
    check('P8: storage_driver.form=absent -> BLOCKED_KO with the analyst\'s evidence, before any build', r.result?.stop_reason === 'BLOCKED_KO' && has(r.result?.detail, 'storage_driver.form=absent') && has(r.result?.detail, 'synthetic: no vendor module') && !r.calls.some(c => c.label === 'build' || c.label === 'qemu-tree-reset'), JSON.stringify(r.result))
    const rec = byLabel(r, /^record-blocker$/)[0]
    check('P8: ... recorded as a blockers.jsonl row the way BLOCKED_CARVE is (record.py blocker code= detail=, plus a journal note)', rec && has(rec.prompt, 'record.py "/wd" blocker code=BLOCKED_KO') && has(rec.prompt, 'detail=') && has(rec.prompt, 'journal.sh'), rec && rec.prompt)
    check('P8: ... and the note says what to do', has(r.result?.note, '드라이버가 모듈로도 빌트인으로도 없어'), r.result?.note)
    for (const form of ['builtin', 'module']) {
      const rr = await go({ ...BASE_ARGS, runtime_round_cap: 1 }, { form, evidence: 'synthetic' })
      check('P8: form=' + form + ' is not a blocker (a missing .ko with a built-in driver is a reachable run)', rr.result?.stop_reason !== 'BLOCKED_KO' && rr.calls.some(c => c.label === 'build'), JSON.stringify(rr.result?.stop_reason))
    }
    const rn = await go({ ...BASE_ARGS, runtime_round_cap: 1 }, null)
    check('P8: no storage_driver report is not a blocker', rn.result?.stop_reason !== 'BLOCKED_KO', '')
    const r1 = await go({ ...BASE_ARGS, target: 'F1', runtime_round_cap: 1 }, absent)
    check('P8: F1 does not need the kernel side, so absent does not stop it', r1.result?.stop_reason !== 'BLOCKED_KO' && r1.calls.some(c => c.label === 'build'), JSON.stringify(r1.result?.stop_reason))
    const rc = await run(fn, { ...BASE_ARGS, runtime_round_cap: 1 }, responder({ obs: () => mkObs(), prior: { ...MT_PRIOR, carve_is_full: false, stages: [MT_STAGES[0]], storage_driver: absent } }))
    check('P8: the existing blockers keep their precedence (a carve is reported before BLOCKED_KO)', rc.result?.stop_reason === 'BLOCKED_CARVE', JSON.stringify(rc.result?.stop_reason))
  })

  // ---------------------------------------------------------------- S: static facts about the source
  await block('S', async () => {
    const src = fs.readFileSync(PJ, 'utf8')
    const code = src.split('\n').filter(l => !/^\s*(\/\/|\*|\/\*)/.test(l)).join('\n')
    const agentCalls = (code.match(/\bagent\(/g) || []).length
    const kitCalls = (code.match(/\bfamilyContext\(\)/g) || []).length - 1       // minus the definition
    // delegation sites: shell() relays commands (no family), the verifier and the package
    // agent do not read family material; every other agent() call does.
    const DELEGATION_SITES = ['fixer-general', 'static-analyzer prior', 'static-analyzer re-derivation', 'static-analyzer token correction', 'machine build',
      'static-analyzer escalation', 'static-analyzer memdump evidence', 'supervisor', 'fault-classifier', 'specialist fixer']
    const NO_FAMILY = ['shell relay', 'verifier', 'package']
    check('S: ' + agentCalls + ' agent() call sites = ' + DELEGATION_SITES.length + ' delegation sites + ' + NO_FAMILY.length + ' that read no family material', agentCalls === DELEGATION_SITES.length + NO_FAMILY.length, 'agent( count ' + agentCalls)
    check('S: every delegation site puts familyContext() in its prompt (' + kitCalls + ' of ' + DELEGATION_SITES.length + ')', kitCalls === DELEGATION_SITES.length, 'familyContext() calls ' + kitCalls)
    check('S: the real MediaTek profile names at least one table and a runbook (the checks above would be vacuous otherwise)', (KIT.knowledge || []).length >= 1 && !!KIT.runbook, JSON.stringify(KIT))
    check('S: no device value (an address) lives in pipeline.js', !/0x[0-9a-fA-F]{3,}/.test(code), (code.match(/0x[0-9a-fA-F]{3,}/g) || []).join(','))
    check('S: KNOWLEDGE is no longer a constant', !/\bconst KNOWLEDGE\b/.test(code) && /\blet KNOWLEDGE\b/.test(code), '')
    check('S: the three phase-1 smoke strings are still there', ['route === GENERAL_FIXER', 'KNOWN_FIXERS.includes(sup?.prescribed_fixer)', "route === 'revert'", 'candidates.slice(0, 3)', 'sync_machine.sh', 'BLOCKED_ENV'].every(t => src.includes(t)), '')
    const known = /KNOWN_FIXERS = \[([^\]]*)\]/.exec(src)
    check('S: KNOWN_FIXERS is the list smoke.sh pins', known && [...known[1].matchAll(/'([^']+)'/g)].map(m => m[1]).join(',') === 'fixer-memory,fixer-el3,fixer-bootflow,fixer-secureboot,fixer-storage,fixer-kernel', known && known[1])
    check('S: the five phases are unchanged', ['Analyze', 'Build', 'Loop', 'Verify', 'Package'].every(t => src.includes("phase('" + t + "')")), '')
  })

  tmpdirs.forEach(d => fs.rmSync(d, { recursive: true, force: true }))
  console.log(out.join('\n'))
}
main().catch(e => { console.log('FAIL harness crashed :: ' + (e && e.stack)); process.exit(1) })
PF_SCENARIOS_JS

    # smoke.sh 는 pipeline.js 의 문법을 검사하지 않는다. 최상위 await·return 이 있는 스크립트라
    # `node --check` 가 맞지 않으므로, 워크플로 런타임이 하듯 비동기 함수 본문으로 컴파일해 본다.
    out=$(node -e '
const fs = require("fs")
const src = fs.readFileSync(process.argv[1], "utf8").replace(/^export const meta/m, "const meta")
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
try { new AsyncFunction("args", "log", "agent", "phase", "budget", src); console.log("ok") }
catch (e) { console.log("SYNTAX " + e.message) }' "$PJ" 2>&1)
    chk "pipeline.js 가 컴파일된다" "$out" "ok"

    hdr "pipeline 2. 시뮬레이션과 실행 (에이전트 대본, 파이프라인이 낸 명령의 실제 실행)"
    SBOOT_TEST_TMP="$PF" node "$PF/scenarios.js" "$REPO" > "$PF/out.txt" 2> "$PF/err.txt"
    [ -s "$PF/err.txt" ] && bad "시나리오 실행기가 stderr 를 냈다" "$(head -c 400 "$PF/err.txt")"
    N_PASS=0; N_FAIL=0
    while IFS= read -r line; do
        case "$line" in
            "PASS "*) ok "${line#PASS }"; N_PASS=$((N_PASS+1)) ;;
            "FAIL "*) what="${line#FAIL }"; detail=""; case "$what" in *" :: "*) detail="${what#* :: }" ;; esac
                      bad "${what%% :: *}" "$detail"; N_FAIL=$((N_FAIL+1)) ;;
            *) [ -n "$line" ] && printf '        %s\n' "$line" ;;
        esac
    done < "$PF/out.txt"
    n_total=$((N_PASS+N_FAIL))
    [ "$n_total" -ge 150 ] && ok "시나리오 검사 $n_total 건이 실제로 돌았다 (대본이 비어 있지 않다)" \
                           || bad "시나리오 검사가 너무 적다 ($n_total 건)" "실행기가 중간에 멈췄을 수 있다: $(head -c 300 "$PF/err.txt")"

    hdr "pipeline 3. 변조 — 약속 하나를 깨뜨린 사본을 시험이 잡는가"
    MUTS="classifier-without-family-kit abort-round-counted-twice reached-goals-overreports
          surface-none-is-a-static-blocker arm32-alone-blocks negative-console-saved-as-a-round
          script-bypass-count-ignored unprovable-tree-is-built-on host-lines-read-as-bootloader
          kernel-metrics-always-recorded negative-test-before-a-passing-stage-1 verify-trace-not-passed
          uart-alive-reads-as-banner-observed stop-reports-no-verification-bypass round-cap-reports-no-verification-bypass
          stop-journal-counts-the-advanced-index kernel-log-path-not-given
          guest-filter-reads-console-as-text negative-console-keeps-kernel-timestamps
          token-names-never-checked
          family-lines-relative detected-arch-ignored unknown-arch-never-blocks explicit-arch-derived-anyway
          kernel-assets-never-staged staging-exit-4-reads-as-failure provisional-arch-kept-silently round-restarts-at-one
          round-cap-counts-the-absolute-number round-base-ignores-the-logs round-base-counts-the-negative-range
          null-kernel-log-becomes-a-path kernel-task-regex-by-environment owner-column-excludes-build
          ko-without-an-emitter build-prompt-not-told-to-read run-schema-lacks-the-log-fields
          plugin-root-trailing-slash-kept registry-and-templates-relative blocked-asset-hides-the-staging"
    # 변조 사본마다 시나리오 전체를 돌리므로(수 초) 몇 개씩 묶어 병렬로 돌린다. 각 실행은 자기 임시
    # 폴더만 쓰고, 결과는 순서대로 읽는다.
    running=0
    for m in $MUTS; do
        ( SBOOT_MUTATE="$m" SBOOT_TEST_TMP="$PF" node "$PF/scenarios.js" "$REPO" > "$PF/mut_$m.out" 2>/dev/null ) &
        running=$((running+1)); [ $((running % 6)) -eq 0 ] && wait
    done
    wait
    for m in $MUTS; do
        out=$(cat "$PF/mut_$m.out" 2>/dev/null)
        if printf '%s\n' "$out" | grep -q 'mutation did not apply'; then
            bad "변조 $m 가 적용되지 않았다" "pipeline.js 의 해당 코드가 옮겨졌다 — 시험의 변조 정의를 고치세요"
        elif printf '%s\n' "$out" | grep -q '^FAIL'; then
            ok "변조 $m 를 시험이 잡는다 ($(printf '%s\n' "$out" | grep -c '^FAIL') 건 실패)"
        else
            bad "변조 $m 를 시험이 잡지 못한다" "이 약속은 지금 아무 시험도 지키지 않는다"
        fi
    done

    rm -rf "$PF"
}
pf_main
parts_finish
