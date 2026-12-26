#!/usr/bin/env node
import { gate, execute } from "./dev-gate.mjs";
import { assertEvidence, dirtyWorktree, DOC_ONLY_RE, fingerprint } from "./dev-evidence.mjs";
import { deliver } from "./dev-delivery.mjs";
import os from "node:os";
import fs from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createHash } from "node:crypto";
import { execFileSync, spawn } from "node:child_process";
import { next } from "./dev-next.mjs";
import { worker as runWorker, lease } from "./dev-worker.mjs";
import { setup, verify, cleanup } from "./dev-worktree.mjs";
import { checkPlan, storyContext } from "./dev-plan-check.mjs";
import { isPrdFile, parseStories, PRD_FORMAT } from "./document-parser.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const factory = fs.existsSync(join(here,"factory")) ? join(here,"factory") : join(here,"../../beerfac_factory/scripts/factory");
const read = file => fs.readFileSync(file,"utf8");
const json = file => JSON.parse(read(file));
const hash = obj => createHash("sha256").update(JSON.stringify(obj)).digest("hex");
const requireThat = (ok, message) => { if (!ok) throw Error(message); };
const git = (cwd, ...args) => execFileSync("git", args, {cwd,encoding:"utf8"}).trimEnd();

async function run(project, approve) {
  const {dir} = next(project);
  const owner = lease(dir);
  const lock = {
    addWorker(pid) { owner.addWorker(pid); for (const r of resources) r.addWorker(pid); },
    removeWorker(pid) { owner.removeWorker(pid); for (const r of resources) r.removeWorker(pid); },
    worker(pid) { owner.worker(pid); for (const r of resources) r.worker(pid); },
    release() { owner.release(); }
  };
  const resources = [];
  try {
    const match = project.match(/^PROJ-(\d+)-(.+)$/);
    requireThat(match, "Invalid project " + project);
    const [ , x, theme ] = match;
    const state = () => json(join(dir,"state.json"));
    const dev = state().dev ?? {version:1, action:"checkpoint", attempts:{}, wave:0, spaces:[]};
    const planDir = join(dir,"3-4_plan"), planFile = join(planDir,"dev.json");
    const prds = join(dir,"2_PRDs");
    const call = (args, cwd = process.cwd(), input, options={}) => execFileSync("bash",[factory,...args],{
      cwd, input, stdio:["pipe","pipe","inherit"], env:{...process.env,...options,FACTORY_PROJECTS_DIR:dirname(dir)}
    });
    const callAsync = (args, cwd = process.cwd(), input, options={}) => new Promise((resolveCall, rejectCall) => {
      const child = spawn("bash", [factory, ...args], {
        cwd, stdio: ["pipe", "pipe", "inherit"], env: { ...process.env, ...options, FACTORY_PROJECTS_DIR: dirname(dir) }
      });
      const chunks = [];
      child.stdout.on("data", c => chunks.push(c));
      child.on("error", rejectCall);
      child.on("close", (code, sig) => code === 0
        ? resolveCall(Buffer.concat(chunks))
        : rejectCall(Error(`Command failed: bash ${factory} ${args.join(" ")} (exit ${sig || code})`)));
      if (input !== undefined) child.stdin.end(input);
      else child.stdin.end();
    });
    const save = () => call(["state","dev-save",x,theme],process.cwd(),JSON.stringify(dev));
    function move(action,phase,status="running") {
      dev.action = action;
      call(["state","transition",x,theme,phase,status,"--dev"],process.cwd(),JSON.stringify(dev));
    }
    function advance(action,phase) {
      const current = state();
      if (current.status === "running") move(dev.action,current.phase,"done");
      move(action,phase,phase === "done" ? "done" : "running");
    }
    const task = (action, extra={}) => {
      const phase = ({"review-inputs":"checkpoint","review-plan":"plan",repair:"implement",integration:"validate","review-documentation":"document"})[action] ?? action;
      const home = fs.existsSync(join(here,"factory")) ? join(here,"../templates/dev") : dirname(here);
      const instructions = join(home,"subskills",phase+".md");
      const refs = ({plan:["wave-contract","gate"],validate:["qa","review-evidence"],document:["documentation"]})[phase] ?? [];
      const guidance = [instructions,...refs.map(name=>join(home,"references",name+".md"))]
        .filter(file=>fs.existsSync(file)).map(read).join("\n");
      return {action,project,dir,planFile,factory, ...extra,
        guidance: guidance || "Follow the installed beerfac_4-dev "+phase+" instructions."};
    };
    async function measured(check, runCheck) {
      const start = Date.now();
      let exit_code = 1;
      try {
        const result = await runCheck();
        exit_code = 0;
        return result;
      } finally {
        try {
          call(["log","emit",x,theme,"check.completed","--duration-ms",String(Math.max(0,Date.now()-start)),
            "--data",JSON.stringify({check,exit_code})]);
        } catch (error) {
          if (process.env.FACTORY_LOG_STRICT === "1") throw error;
          console.warn("Could not log",check);
        }
      }
    }
    // Derive progress from the existing cursor on every resume. Diagnostics
    // go to stderr so stdout remains a single machine-readable response.
    let waves = [];
    function progress(label) {
      const total = new Set(dev.criteria.map(id => id.split("-AC-")[0])).size;
      const complete = ["integrate","validate","document","delivery","cleanup"].includes(dev.action);
      const prior = waves.slice(0,complete ? waves.length : dev.wave);
      const done = new Set(prior.flatMap(w => w.stories.map(s => s.id)));
      for (const id of dev.finished ?? []) done.add(id);
      const german = /^de(?:$|[_.-])/i.test(process.env.LC_ALL || process.env.LC_MESSAGES || process.env.LANG || "");
      const count = german ? done.size+" von "+total+" Stories umgesetzt" : done.size+" of "+total+" stories implemented";
      console.error("[progress] "+count+" · "+label);
    }
    async function worker(cwd,request,{review=false,onAdvice,finishStory}={}) {
      const target = request.context?.story?.id ?? request.workspace?.id ?? request.repo;
      const label = [request.action,target].filter(Boolean).join(" ");
      try {
        const result = await runWorker(lock,cwd,request,review,1800,onAdvice);
        finishStory?.();
        progress(label);
        return result;
      } catch (error) {
        progress(label+" · blocked");
        throw error;
      }
    }
    function reviewTask(request) {
      const stage = ({"review-plan":"plan",integration:"implementation","review-documentation":"docs"})[request.action] ?? "qa";
      const record = rows => call(["findings","add",x,theme,"--stage",stage],process.cwd(),
        rows.map(({summary,severity,file,line,story_id})=>JSON.stringify({
          source:stage==="qa" ? "qa" : "review", summary,file,line,story_id,
          severity:severity==="suggestion" ? "low" : severity
        })).join("\n"));
      return measured(request.action,async ()=>{
        try { return await worker(process.cwd(),request,{review:true,onAdvice:record}); }
        catch (error) {
          if (error.findings && ["plan","docs"].includes(stage)) record(error.findings);
          throw error;
        }
      });
    }
    const findings = () => JSON.parse(call(["findings","list",x,theme])).findings;
    function checkOpen() {
      const blocker = findings().find(f=>f.status==="open" && ["critical","high"].includes(f.severity));
      requireThat(!blocker,"Resolve open finding "+blocker?.id);
    }
    function inputs() {
      checkOpen();
      const file = join(dir,"1_concept","PROJ-"+x+"-concept.md");
      call(["check","concept",file,"--profile","proj","--strict-template"]);
      const concept = read(file);
      requireThat(/^- Delivery track: full pipeline \(in-repo build\)\s*$/m.test(concept) && /^## Status\s+Approved/im.test(concept), "Approved full pipeline concept required");
      call(["check","prds",prds,"--strict"]);
      call(["check","architecture",join(planDir,"PROJ-"+x+"-architecture.md"),prds]);
      const files = fs.readdirSync(prds).filter(isPrdFile);
      const ids = files.flatMap(name => {
        const m = name.match(/^PROJ-\d+-PRD-\d+/);
        requireThat(m && name.startsWith("PROJ-"+x+"-PRD-"), "Wrong project PRD");
        const prefix = m[0];
        return parseStories(read(join(prds,name)),PRD_FORMAT).map(s => s.acs.map(ac => [prefix,s.id,ac.id].join("-")));
      });
      if (concept.includes("- Authored via: concept compact track"))
        requireThat(files.length === 1 && ids.length <= 3 && concept.includes("Compact scope: "+ids.length+" stories,"), "Compact scope changed. Return to discovery.");
      for (const dep of state().depends_on ?? []) {
        const matches = fs.readdirSync(dirname(dir)).filter(n => n.startsWith(dep+"-"));
        requireThat(matches.length === 1 && json(join(dirname(dir),matches[0],"state.json")).lifecycle === "shipped", "Unmet prerequisite "+dep);
      }
      return ids.flat().sort();
    }
    const configured = () => fs.existsSync(join(planDir,"wave-gate-config.json"));
    function planDigest() {
      return hash(fs.readdirSync(planDir).sort().filter(n => /\.(md|json)$/.test(n) && n !== "findings.json")
        .map(n => [n,read(join(planDir,n))]));
    }
    for (;;) {
      const {action,digest} = next(project);
      if (action === "done") return {action,project};
      if (action === "checkpoint") {
        requireThat(approve === digest, "Confirm reviewed inputs with --approve "+digest);
        dev.criteria = inputs();
        dev.review = { ok: true, verifiedBy: "inputs", digest, summary: "Verified approved concept, PRDs, architecture and prerequisites." };
        requireThat(next(project).digest === digest,"Inputs changed during review");
        if (state().status === "pending") move("checkpoint","CP1");
        dev.approval = digest;
        move("plan","CP1","approved");
        continue;
      }
      if (action === "plan") {
        if (!fs.existsSync(planFile)) await worker(planDir,task("plan"));
        const plan = json(planFile);
        checkPlan(plan,{newPlan:true});
        const ids = plan.waves.flatMap(w => w.stories.flatMap(s => s.criteria.map(c=>c.id))).sort();
        requireThat(hash(ids) === hash(dev.criteria),"Plan must cover every reviewed criterion exactly once");
        if (configured()) call(["check","plan",planDir]);
        const before = planDigest();
        dev.planReview = await reviewTask(task("review-plan",{digest:before}));
        requireThat(before === planDigest() && next(project).digest === dev.approval,"Plan or inputs changed during review");
        checkOpen();
        dev.plan = before;
        move("setup","P0");
        continue;
      }
      requireThat(dev.plan && dev.plan === planDigest() && dev.planReview?.session && (dev.review?.ok || dev.review?.session), "Missing review or changed plan. Restore reviewed plan before resume.");
      const plan = json(planFile);
      waves = plan.waves;
      if (!resources.length) {
        for (const name of [...new Set(plan.waves.flatMap(w=>w.locks))].sort()) {
          const path = join(os.tmpdir(),"beerfac-"+process.getuid()+"-"+hash(name));
          fs.mkdirSync(path,{recursive:true,mode:0o700});
          resources.push(lease(path));
        }
      }
      if (action === "setup") {
        for (const w of plan.waves) for (const story of w.stories) for (const ac of story.criteria)
          for (const key of ac.env) requireThat(process.env[key],"Missing required environment "+key);
        for (const repo of plan.repos) {
          const space = setup(project,repo);
          if (!dev.spaces.some(s=>s.id===space.id)) { dev.spaces.push(space); save(); }
        }
        advance("implement","P5");
        continue;
      }
      const spaces = dev.spaces;
      requireThat(spaces.length === plan.repos.length,"Incomplete workspaces");
      if (action !== "cleanup") for (const space of spaces) verify(project,space);
      const wave = plan.waves[dev.wave];
      if (action === "implement") {
        if (dev.startWave !== dev.wave) {
          dev.startWave = dev.wave;
          dev.bases = spaces.map(s=>({id:s.id,head:git(s.path,"rev-parse","HEAD")}));
          save();
        }
        for (const story of wave.stories) {
          if (dev.finished?.includes(story.id)) continue;
          const space = spaces.find(s=>s.id===story.repo);
          requireThat(space, "Missing workspace for " + story.repo);
          const context = storyContext(plan,story.id);
          const current = git(space.path,"rev-parse","HEAD");
          const head = dev.started?.head ?? current;
          requireThat(!dev.started || dev.started.story===story.id,"Unexpected interrupted story");
          const checkOwnership = () => {
            const dirty = dirtyWorktree(space.path);
            requireThat(!dirty.length,"Inspect uncommitted work before resume");
            const files = git(space.path,"diff","--no-renames","--name-only","-z",head).split("\0").filter(Boolean);
            requireThat(files.every(f=>story.files.includes(f)), "Story edited unowned files");
          };
          checkOwnership();
          if (!dev.started) { dev.started={story:story.id,head}; save(); }
          const request = task(dev.failure ? "repair" : "implement",{context,failure:dev.failure});
          await worker(space.path,request,{finishStory() {
            checkOwnership();
            delete dev.started;
            (dev.finished ??= []).push(story.id);
            save();
          }});
        }
        dev.action = "gate"; save(); continue;
      }
      const criteria = space => plan.waves.slice(0,dev.wave+1).flatMap(w=>w.stories)
        .filter(s=>s.repo===space.id).flatMap(s=>s.criteria);
      const docOnlyOption = space => {
        if (!dev.docs?.some(d=>d.id===space.id)) return undefined;
        const head = dev.evidence?.find(e=>e.id===space.id)?.head;
        return head ? { docOnlyFrom: head } : undefined;
      };
      const codeSnapshot = () => spaces.map(space=>fingerprint(space,criteria(space),docOnlyOption(space)));
      const fullSnapshot = () => spaces.map(space=>fingerprint(space,criteria(space)));
      const validate = () => {
        requireThat(next(project).digest === dev.approval && planDigest() === dev.plan,"Reviewed inputs changed");
        for (const space of spaces) {
          verify(project,space);
          const evidence = dev.evidence.find(e=>e.id===space.id);
          const opt = docOnlyOption(space);
          const head = git(space.path,"rev-parse","HEAD");
          requireThat(evidence && (opt || evidence.head === head),"Missing evidence or changed head");
          assertEvidence(space,criteria(space),evidence.receipts,evidence.digest,opt);
        }
      };
      async function proveSpace(space) {
        const checks = criteria(space);
        if (!checks.length) return null;
        const head = git(space.path,"rev-parse","HEAD");
        const digest = fingerprint(space,checks);
        const prior = dev.evidence?.find(e=>e.id===space.id);
        if (prior && prior.head === head && prior.digest === digest && !wave.stories.some(s=>s.repo===space.id)) {
          assertEvidence(space,checks,prior.receipts,prior.digest);
          return prior;
        }
        const receipts = await measured("acceptance",()=>gate(space,checks,lock));
        if (configured()) {
          const receiptsFile = join(os.tmpdir(),`beerfac-receipts-${process.pid}-${Date.now()}-${space.id}.json`);
          try {
            fs.writeFileSync(receiptsFile,JSON.stringify(receipts.map(r=>({...r,head}))),{mode:0o600});
            call(["gate","wave","--verified-receipts",receiptsFile,String(dev.wave+1),x,theme],space.path,undefined,{
              WAVE_BASE_SHA:dev.bases.find(b=>b.id===space.id).head,
              FACTORY_DEV_REPO:space.id,
              FACTORY_DEV_BASE:space.base,
            });
          } finally { fs.rmSync(receiptsFile,{force:true}); }
        }
        assertEvidence(space,checks,receipts,digest);
        return {id:space.id,head,digest,receipts};
      }
      async function prove() {
        const raw = !configured() && spaces.length > 1 && !(wave.locks?.length)
          ? await Promise.all(spaces.map(proveSpace))
          : await (async () => { const out = []; for (const space of spaces) out.push(await proveSpace(space)); return out; })();
        dev.evidence = raw.filter(Boolean);
      }
      const assessRisk = () => {
        const risks = spaces.map(s=>({repo:s.id,profile:call(["check","risk",x,theme,"--base",s.base],s.path).toString().trim()}));
        const profile = plan.risk === "small" && risks.every(r=>r.profile.split("\n")[0]==="fast") ? "fast" : "full";
        const tier = plan.risk === "critical" || risks.some(r=>/migration\/schema|auth\/session|unescaped HTML|data persisted or deleted/i.test(r.profile))
          ? "critical" : profile === "fast" ? "small" : "standard";
        return { risks, profile, tier };
      };
      const needsIntegration = () => plan.repos.length > 1 || assessRisk().tier === "critical";
      async function inspect(name) {
        const snap = name === "review-documentation" ? fullSnapshot : codeSnapshot;
        const before = hash(snap());
        const { risks, profile, tier } = assessRisk();
        const review = await reviewTask(task(name,{spaces,risks,profile,tier,evidence:dev.evidence,repairs:dev.repair}));
        requireThat(hash(snap())===before,"Reviewer changed workspace");
        validate();
        return {...review,tier,snapshot:before};
      }
      async function quality(space,review) {
        const repo = plan.repos.find(r=>r.id===space.id);
        const cfg = configured() ? json(join(planDir,"wave-gate-config.json")) : null;
        const commands = new Set(criteria(space).filter(c=>c.cwd===".").map(c=>c.command));
        // The configured seal already requires these exact commands and handles shared locks.
        if (cfg) {
          commands.add(cfg.build_cmd);
          commands.add(cfg.lint_cmd ?? "npm run lint");
          for (const c of cfg.phase_commands ?? []) if (c.phase==="quality") commands.add(c.command);
        }
        for (const kind of ["build","typecheck","lint","regression"]) {
          const command = repo.checks?.[kind]?.command;
          if (!command || commands.has(command)) continue;
          await measured(kind,()=>execute({command,timeout:1800},space.path,lock))
            .catch(error=>{ throw Error(space.id+" "+kind+" failed: "+error.message); });
          commands.add(command);
        }
        if (!cfg) return;
        const env = {FACTORY_DEV_BASE:space.base,FACTORY_DEV_REPO:space.id};
        const q = (...args)=>call(["quality",x,theme,...args],space.path,undefined,env);
        const qAsync = (...args)=>callAsync(["quality",x,theme,...args],space.path,undefined,env);
        const progress = join(dir,"5_progress",space.id);
        fs.mkdirSync(progress,{recursive:true});
        const report = join(progress,"integration.md");
        fs.writeFileSync(report,review.summary+"\n");
        fs.closeSync(fs.openSync(join(progress,"PROJ-"+x+"-progress.md"),"a"));
        q("review",report);
        // Mutation runs alone first (mutators may touch files; coverage/sonar consume resulting tests).
        if (cfg.mutation_cmd) await qAsync("run","mutation");
        const parallelKinds = ["build","lint",...(cfg.coverage_cmd ? ["coverage"] : [])];
        const qualityPhase = (cfg.phase_commands ?? []).filter(c=>c.phase==="quality");
        for (const cmd of qualityPhase) if (!cmd.auth_consuming) parallelKinds.push("test:"+cmd.label);
        const maxConc = Math.min(3, parallelKinds.length);
        if (maxConc > 1) {
          let cursor = 0;
          await Promise.all(Array.from({length:maxConc}, async () => {
            while (cursor < parallelKinds.length) {
              const kind = parallelKinds[cursor++];
              await qAsync("run",kind);
            }
          }));
        } else {
          for (const kind of parallelKinds) await qAsync("run",kind);
        }
        for (const cmd of qualityPhase) if (cmd.auth_consuming) await qAsync("run","test:"+cmd.label);
        if (cfg.sonar_required === true || fs.existsSync(join(space.path,"sonar-project.properties"))) {
          await qAsync("run","sonar");
          q("sonar-issues",join(progress,"sonar-issues.json"));
        } else q("skip-sonar","project not configured");
        call(["quality","seal",x,theme],space.path,undefined,env);
      }
      async function ensureQuality(review) {
        const current = hash(codeSnapshot());
        if (dev.qualitySnapshot === current) return;
        if (spaces.length > 1 && !(wave.locks?.length)) {
          const outcomes = await Promise.allSettled(spaces.map(space=>quality(space,review)));
          const failure = outcomes.find(o=>o.status==="rejected");
          if (failure) throw failure.reason;
        } else for (const space of spaces) await quality(space,review);
        validate();
        requireThat(current===hash(codeSnapshot()),"Quality checks changed workspace");
        dev.qualitySnapshot = current;
        save();
      }
      function recordFindings(rawFindings, kind) {
        const source = kind === "integration" ? "review" : "qa";
        const stage = kind === "integration" ? "implementation" : "qa";
        const rows = rawFindings.map(({severity,summary,file,line,story_id})=>
          ({source,severity,summary,file,line,story_id}));
        call(["findings","add",x,theme,"--stage",stage],process.cwd(),rows.map(r=>JSON.stringify(r)).join("\n"));
        const stories = [...new Set(rows.map(r=>r.story_id).filter(Boolean))];
        requireThat(stories.length === 1,"Review findings need manual reconciliation");
        const story_id = stories[0];
        let context;
        try { context = storyContext(plan,story_id); }
        catch { throw Error("Review findings need manual reconciliation"); }
        const space = spaces.find(s=>s.id===context.story.repo);
        const ids = findings().filter(f=>f.status==="open" && (f.source===source || f.sources?.includes(source)) &&
          f.story_id===story_id && rows.some(r=>r.summary===f.summary)).map(f=>f.id);
        requireThat(ids.length,"Review findings need manual reconciliation");
        dev.repair = {story_id,ids,head:git(space.path,"rev-parse","HEAD"),findings:rows};
        save();
        throw Error("Confirmed findings recorded. Resume to repair "+story_id);
      }
      async function reviewWithRecovery(name) {
        if (dev.repair) {
          const pending = dev.repair;
          const context = storyContext(plan,pending.story_id);
          const space = spaces.find(s=>s.id===context.story.repo);
          const index = plan.waves.findIndex(w=>w.id===context.wave);
          const count = dev.attempts[index] ?? 0;
          requireThat(count < 3,"Repair limit exhausted for "+pending.story_id);
          dev.attempts[index]=count+1; save();
          await worker(space.path,task("repair",{context,failure:pending}));
          const head = git(space.path,"rev-parse","HEAD");
          const files = git(space.path,"diff","--no-renames","--name-only","-z",pending.head,head).split("\0").filter(Boolean);
          requireThat(files.length && files.every(f=>context.story.files.includes(f)),"Repair missing or outside ownership");
          await prove();
          let reviewed, failedKind = "integration";
          try {
            if (name !== "integration" && needsIntegration()) dev.integration = await inspect("integration");
            else if (name !== "integration") dev.integration = { ok: true, skipped: "covered-by-qa", summary: "Skipped separate integration review (covered by independent QA).", findings: [], snapshot: hash(codeSnapshot()) };
            failedKind = name;
            reviewed = await inspect(name);
          } catch (error) {
            if (!error.findings) throw error;
            for (const id of pending.ids) call(["findings","set-status",x,theme,id,"fixed",head]);
            delete dev.repair;
            save();
            recordFindings(error.findings, failedKind);
          }
          for (const id of pending.ids) call(["findings","set-status",x,theme,id,"fixed",head]);
          delete dev.repair;
          save();
          return reviewed;
        }
        try { return await inspect(name); }
        catch (error) {
          if (!error.findings) throw error;
          recordFindings(error.findings, name);
        }
      }
      if (action === "gate") {
        try { await prove(); }
        catch (error) {
          const count = dev.attempts[dev.wave] ?? 0;
          requireThat(count < 3, "Repair limit exhausted: "+error.message);
          dev.attempts[dev.wave] = count+1;
          dev.failure = error.message.slice(0,4096);
          dev.action = "implement"; dev.finished = [];
          save(); progress("gate · blocked"); throw Error("Gate failed. Resume for repair "+(count+1)+": "+dev.failure);
        }
        delete dev.failure;
        dev.finished = [];
        if (dev.wave+1 < plan.waves.length) { dev.wave++; dev.action="implement"; }
        else dev.action="integrate";
        save(); continue;
      }
      if (action === "integrate") {
        if (!dev.repair) validate();
        if (dev.repair || dev.integration?.snapshot !== hash(codeSnapshot())) {
          if (!dev.repair && !needsIntegration()) {
            dev.integration = {
              ok: true,
              skipped: "covered-by-qa",
              summary: "Skipped separate integration review (covered by independent QA).",
              findings: [],
              snapshot: hash(codeSnapshot()),
            };
          } else {
            dev.integration = await reviewWithRecovery("integration");
          }
          save();
        }
        await ensureQuality(dev.integration);
        advance("validate","P6"); continue;
      }
      if (action === "validate") {
        if (!dev.repair) validate();
        if (!dev.repair) requireThat(dev.integration?.snapshot===hash(codeSnapshot()),"Integration review stale");
        if (dev.repair || dev.qa?.snapshot !== hash(codeSnapshot())) {
          dev.qa = await reviewWithRecovery("validate");
          save();
        }
        checkOpen();
        await ensureQuality(dev.qa);
        advance("document","P7"); continue;
      }
      if (action === "document") {
        if (!dev.documenting) {
          validate();
          requireThat(dev.qa?.snapshot===hash(codeSnapshot()),"QA stale");
          if (configured() || plan.repos.some(r=>r.checks)) requireThat(dev.qualitySnapshot===hash(codeSnapshot()),"Quality gate stale");
          dev.documenting=true; save();
        }
        for (const space of spaces) {
          if (dev.docs?.some(d=>d.id===space.id)) continue;
          const base = dev.evidence.find(e=>e.id===space.id)?.head ?? git(space.path,"rev-parse","HEAD");
          const result = await worker(space.path,task("document",{workspace:space}));
          requireThat(!dirtyWorktree(space.path).length,"Inspect uncommitted work before resume");
          const files = git(space.path,"diff","--no-renames","--name-only","-z",base,"HEAD").split("\0").filter(Boolean);
          requireThat(files.every(f=>DOC_ONLY_RE.test(f)), "Unexpected change during documentation");
          const report = call(["check","caps",space.path],space.path).toString();
          if (report.includes("WARN")) console.warn(report.trim());
          (dev.docs ??= []).push({id:space.id,base,head:git(space.path,"rev-parse","HEAD"),files,...result});
          save();
        }
        validate();
        requireThat(dev.qa?.snapshot===hash(codeSnapshot()),"QA stale");
        const unchanged = dev.docs.every(d=>!d.files?.length);
        const routine = dev.qa.tier !== "critical" && plan.repos.length === 1 &&
          plan.docsRisk === "routine" && dev.docs.every(d=>d.files?.every(f=>/^README(\.md)?$/i.test(f)));
        if (routine && !unchanged) {
          dev.docReview = {ok:true, skipped:"routine-readme",summary:"QA covered behavior. Documentation worker verified README.",snapshot:hash(fullSnapshot())};
        } else if (unchanged) {
          dev.docReview = { ok: true, skipped: "no-documentation-changes", summary: "No documentation files changed.", findings: [], snapshot: hash(fullSnapshot()) };
          save();
        } else {
          dev.docReview = await inspect("review-documentation");
          checkOpen();
        }
        advance("delivery","P8"); continue;
      }
      if (action === "delivery") {
        const mode = plan.delivery ?? "local";
        const maps = new Map();
        for (const draftOnly of mode==="local" ? [false] : [true,false]) {
          for (const space of spaces) {
            validate();
            checkOpen();
            requireThat(dev.qa?.snapshot===hash(codeSnapshot()) && dev.docReview?.snapshot===hash(fullSnapshot()),"Review stale");
            if (configured() || plan.repos.some(r=>r.checks)) requireThat(dev.qualitySnapshot===hash(codeSnapshot()),"Quality gate stale");
            const head = git(space.path,"rev-parse","HEAD");
            const key = JSON.stringify([space.id,space.base,head]);
            if (!maps.has(key)) {
              const diff = execFileSync("git",["diff","--no-ext-diff","--no-textconv","-M",space.base,head,"--"],
                {cwd:space.path,encoding:"utf8",maxBuffer:32*1024*1024});
              const result = await worker(space.path,{action:"pr-map",project,repo:space.id,base:space.base,head,diff},{review:true});
              maps.set(key,result.flows);
              validate();
              checkOpen();
            }
            const result = await deliver({project,dir,workspace:space,mode,factory,head,draftOnly,flows:maps.get(key)});
            if (!draftOnly) {
              requireThat(result.head === head && (mode==="local" || result.ready),"Delivery pending");
              dev.deliveries = [...(dev.deliveries??[]).filter(d=>d.id!==space.id),{id:space.id,...result}];
              save();
            }
          }
        }
        dev.action="cleanup"; save();
        return {action:"cleanup",project,deliveries:dev.deliveries,waiting:"Human merge and updated base refs"};
      }
      if (action === "cleanup") {
        for (const space of spaces) {
          const mergedHead = dev.deliveries.find(d=>d.id===space.id)?.head;
          requireThat(mergedHead && mergedHead!==space.base,"No delivered change to clean");
          cleanup(project,{...space,mergedHead});
        }
        advance("done","done"); continue;
      }

      throw Error("Missing handler for "+action);
    }
  } finally { for (const r of resources) r.release(); lock.release(); }
}
const [project,flag,value,...extra] = process.argv.slice(2);
if (!project || extra.length || (flag && (flag !== "--approve" || !value))) {
  console.error("Usage: factory dev run PROJ-X-theme [--approve DIGEST]"); process.exitCode=64;
} else try { console.log(JSON.stringify(await run(project,value))); }
catch (error) { console.error(error.message); process.exitCode=1; }
