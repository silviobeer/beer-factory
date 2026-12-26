import fs from "node:fs";
import os from "node:os";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import assert from "node:assert/strict";
import {spawnSync,execFileSync} from "node:child_process";
import {lease} from "../skills/beerfac_4-dev/scripts/dev-worker.mjs";
const root = fileURLToPath(new URL("../",import.meta.url));
const factory = join(root,"skills/beerfac_factory/scripts/factory");
const tmp = fs.mkdtempSync(join(os.tmpdir(),"dev-flow-"));
const project="PROJ-902-demo-concept";
const adapter=join(tmp,"worker");
const env={HOME:tmp,PATH:process.env.PATH,FACTORY_ENV:"/dev/null",FACTORY_DEV_WRITER:adapter,FACTORY_DEV_REVIEWER:adapter,
 GIT_AUTHOR_NAME:"Test",GIT_AUTHOR_EMAIL:"test@example.invalid",GIT_COMMITTER_NAME:"Test",GIT_COMMITTER_EMAIL:"test@example.invalid"};
const git=(cwd,...args)=>execFileSync("git",args,{cwd,env,stdio:"pipe"});
fs.writeFileSync(adapter,`#!/usr/bin/env node
const fs=require("fs"), q=JSON.parse(fs.readFileSync(0)), git=(...args)=>require("child_process").execFileSync("git",args);
if(q.action==="pr-map"){
 if(!q.review || !q.diff.includes("example.test.mjs")) process.exit(6);
 console.log(JSON.stringify({session:q.session,ok:true,findings:[],summary:"Map",flows:[
  {title:"Test coverage",before:"No tests",after:"Save and rejection tested",files:["example.test.mjs","README.md"]}
 ]}));process.exit(0);
}
if(q.action==="plan" && process.cwd()!==require("path").dirname(q.planFile)) process.exit(3);
if(q.action==="plan") fs.copyFileSync(process.env.HOME+"/plan",q.planFile);
if(q.action==="implement" && process.env.OUTSIDE){
 fs.writeFileSync("foreign","unowned");git("add","foreign");git("commit","-qm","foreign");process.exit(2);
}
if(q.action==="implement"||q.action==="repair"){
 const fail=q.action==="implement" && q.context.repo.id==="app";
 fs.writeFileSync("example.test.mjs","import test from 'node:test';test('saves',()=>{});test('rejects',()=>{"+(fail?"throw Error()":"")+"});");
 if(q.failure?.story_id) fs.appendFileSync("example.test.mjs","// regression covered");
 git("add","example.test.mjs");git("commit","--allow-empty","-qm","story");
}
if(q.action==="document"){
 fs.writeFileSync("README.md","Updated instructions");git("add","README.md");git("commit","-qm","docs");
}
if(q.action==="validate") fs.appendFileSync(process.env.HOME+"/validate-calls","1\\n");
if(q.action==="validate" && (q.profile!=="full"||!q.risks.length))process.exit(5);
if(q.action==="validate" && process.env.DEFECT){
 console.log(JSON.stringify({session:q.session,ok:false,findings:[{severity:"high",summary:"Regression",story_id:"PROJ-902-PRD-1-US-1"}]}));process.exit(0);
}
if(process.env.STOP===q.action) process.exit(2);
if(q.action==="validate" && process.env.ADVICE){
 console.log(JSON.stringify({session:q.session,ok:true,summary:"Checked",findings:["medium","low","suggestion"].map(severity=>({severity,summary:"Advice "+severity}))}));process.exit(0);
}
console.log(JSON.stringify({ok:true,session:q.session,summary:"Verified changes",findings:[]}));
`,{mode:0o700});
// No real remote exists. Git network operations and both forge CLIs terminate here.
function fakeForge() {
 const bin=join(tmp,"bin");
 fs.mkdirSync(bin);
 env.PATH=bin+":"+env.PATH;
 const real=execFileSync("bash",["-c","command -v git"],{encoding:"utf8"}).trim();
 fs.writeFileSync(join(bin,"git"),`#!/bin/bash
case "$1" in
 remote) echo https://example.org/team/app.git;;
 ls-remote) if [[ "$4" == refs/heads/main ]]; then "${real}" rev-parse main; elif [[ -e "$HOME/pushed" ]]; then cat "$HOME/pushed"; fi;;
 push) "${real}" rev-parse HEAD > "$HOME/pushed";;
 fetch|pull|clone) exit 3;;
 *) exec "${real}" "$@";;
esac
`,{mode:0o700});
 const mock=`#!/usr/bin/env node
 const fs=require("fs"), home=process.env.HOME+"/", args=process.argv.slice(2), gh=process.argv[1].endsWith("/gh");
 const emit=obj=>console.log(JSON.stringify(obj)), head=fs.readFileSync(home+"pushed",{encoding:"utf8",flag:"a+"}).trim();
 const draft=home+"draft", ready=home+"ready";
 if(args.includes("create")){
  fs.writeFileSync(draft, gh?fs.readFileSync(args[args.indexOf("--body-file")+1]):args[args.indexOf("--description")+1],{flag:"wx"});
 }else if(args.includes("--ready")||args.includes("ready")) fs.writeFileSync(ready,"yes",{flag:"wx"});
 else if(args.includes("view"))emit(gh?{state:"OPEN",headRefOid:head}:{state:"opened",sha:head});
 else if(args.some(s=>s.includes("check-runs"))) emit({id:1,status:"completed",conclusion:"success",name:"build",app:{id:1}});
 else if(args.some(s=>s.includes("/statuses"))) emit([]);
 else if(args.some(s=>s.endsWith("/pipelines"))) emit([{id:1,status:"success",source:"push",sha:head}]);
 else if(args.includes("list")||args.some(s=>s.includes("scope=all"))){
  if(!fs.existsSync(draft))emit([]);
  else {
   const branch="proj/PROJ-902-demo-concept",body=fs.readFileSync(draft,"utf8"),open=!fs.existsSync(ready);
   emit([gh?{isCrossRepository:false,headRefName:branch,baseRefName:"main",headRefOid:head,isDraft:open,number:1,url:"review",state:"OPEN",body}:
   {source_branch:branch,target_branch:"main",source_project_id:1,target_project_id:1,sha:head,draft:open,iid:1,web_url:"review",state:"opened",description:body}]);
  }
 }else process.exit(3);
 `;
 for(const name of ["gh","glab"])fs.writeFileSync(join(bin,name),mock,{mode:0o700});
}
const delivery=process.argv[2]??"local";
if(delivery!=="local"){fakeForge();env.FACTORY_DEV_PUBLISH=delivery;}
try {
 for(const multi of delivery==="local"?[false,true]:[false]) {
 const cwd=join(tmp,multi?"external":"single");
 fs.mkdirSync(cwd);
 if(multi) env.FACTORY_PROJECTS_DIR=join(tmp,"projects");
 const dir=join(env.FACTORY_PROJECTS_DIR??join(cwd,"specs"),project);
 const repos=(multi?["service","app"]:["app"]).map(id=>({id,path:multi?join(cwd,id):cwd,base:"main"}));
 for(const r of repos) {git(cwd,"init","-qb","main",r.path);git(r.path,"commit","--allow-empty","-qm","base");}
 let progress="";
 const call=(args,ok=true,extra={})=>{
   const p=spawnSync("bash",[factory,...args],{cwd,env:{...env,...extra},encoding:"utf8"});
   progress+=p.stderr;
   assert.equal(p.status,ok?0:1,p.stderr+p.stdout);
   return ok?p.stdout:p.stderr;
 };
 fs.mkdirSync(dir,{recursive:true});
 call(["state","init","902","demo-concept","concept"]);
 const state=()=>JSON.parse(fs.readFileSync(join(dir,"state.json")));
 fs.cpSync(join(root,"scripts/fixtures/concept/valid/concept-only",project,"1_concept"),join(dir,"1_concept"),{recursive:true});
 for(const name of ["2_PRDs","3-4_plan"])fs.mkdirSync(join(dir,name));
 fs.writeFileSync(join(dir,"3-4_plan/PROJ-902-architecture.md"),`# PROJ-902 Architecture
## Overview
Reuse existing settings.
## PRDs Covered
- PROJ-902-PRD-1
## Cross-Cutting Tech Decisions
### Decision 1: Reuse settings
**Affects:** all
**Summary:** Keep the existing transaction boundary.
## Prerequisites
None.
`);
 const stories=repos.map((repo,i)=>{
   const id="PROJ-902-PRD-1-US-"+(i+1);
   return {id,repo:repo.id,files:["example.test.mjs"],criteria:["saves","rejects"].map((name,j)=>({
     id:id+"-AC-"+(i*2+j+1),command:"node --test --test-reporter=tap example.test.mjs",cwd:".",tests:[name],type:"unit",env:[],timeout:10
   }))};
 });
 fs.writeFileSync(join(dir,"2_PRDs/PROJ-902-PRD-1-settings.md"),`# PROJ-902-PRD-1: Preferences
## Status: Approved
## User Stories
`+stories.map((s,i)=>`### US-${i+1}: Save ${s.repo}
**Given** a user
**When** saving
**Then** preferences persist
- [ ] AC-${2*i+1}: Positive — Save valid input.
- [ ] AC-${2*i+2}: Negative — Reject empty input.
`).join("\n")+`## Edge Cases
Empty input.
## Dependencies
None.
## Technical Requirements
Reuse API.
`);
 fs.writeFileSync(join(tmp,"plan"),JSON.stringify({delivery,docsRisk:"routine",repos:repos.map(r=>({...r,checks:{build:{reason:"No compiler"},typecheck:{reason:"Plain JS"},lint:{reason:"No linter"},regression:{command:"test ! -e $HOME/block-regression && node --test"}},origin:"https://example.org/team/app.git"})),waves:[{id:"one",stories,dependsOn:[],locks:["db-"+tmp]}]}));
 const run=["dev","run",project], digest=JSON.parse(call(["dev","next",project])).digest;
 const held=lease(dir); assert.match(call(run,false),/Active/);held.release();
 fs.writeFileSync(join(dir,".dev-lease"),JSON.stringify({host:os.hostname(),pid:2147483647,id:"stale"}));
 assert.match(call([...run,"--approve",digest],false,{STOP:"review-plan"}),/worker failed/);
 assert.equal(state().dev.action,"plan");
 assert.ok(progress.includes("[progress] 0 of "+stories.length+" stories implemented · review-plan · blocked"),progress);
 const arch=join(dir,"3-4_plan/PROJ-902-architecture.md"), old=fs.readFileSync(arch);
 fs.appendFileSync(arch,"changed");assert.match(call(run,false),/Stale/);fs.writeFileSync(arch,old);
 if(!multi){
   assert.match(call(run,false,{OUTSIDE:"1"}),/worker failed/);
   assert.match(call(run,false),/unowned/);
   const space=state().dev.spaces[0];
   git(space.path,"revert","--no-edit","HEAD");
 }
 const gateFailure=call(run,false,{LC_MESSAGES:"de_CH.UTF-8"});
 assert.match(gateFailure,/Gate failed/);
 for (const [i,story] of stories.entries()) {
   assert.ok(gateFailure.includes((i+1)+" von "+stories.length+" Stories umgesetzt · implement "+story.id),gateFailure);
 }
 assert.ok(gateFailure.includes("0 von "+stories.length+" Stories umgesetzt · gate · blocked"));
 assert.equal(state().dev.attempts[0],1);assert.equal(state().dev.deliveries,undefined);
 if(!multi && delivery==="local"){
   const flag=join(tmp,"block-regression");
   fs.writeFileSync(flag,"");
   assert.match(call(run,false),/regression failed/);
   assert.equal(state().dev.qa,undefined);
   fs.unlinkSync(flag);
 }
 assert.match(call(run,false,{STOP:"validate"}),/worker failed/);
 assert.equal(state().phase,"P6");
 if(!multi) {
   assert.match(call(run,false,{DEFECT:"1"}),/findings recorded/);
   assert.ok(state().dev.repair.ids.length);
 }
 if(multi){
   assert.match(call(run,false,{STOP:"review-documentation"}),/worker failed/);
   const add=spawnSync("bash",[factory,"findings","add","902","demo-concept","--stage","qa"],
     {cwd,env,input:JSON.stringify({source:"qa",severity:"high",summary:"Unresolved"})});
   assert.equal(add.status,0);
   assert.match(call(run,false),/Resolve open finding/);
   assert.equal(state().dev.deliveries,undefined);
   const finding=JSON.parse(call(["findings","list","902","demo-concept"])).findings[0];
   call(["findings","set-status","902","demo-concept",finding.id,"fixed"]);
 }
 progress="";
 const result=JSON.parse(call(run,true,{ADVICE:"1"}));
 for(const repo of repos) assert.ok(progress.includes(stories.length+" of "+stories.length+" stories implemented · pr-map "+repo.id),progress);
 if(!multi) assert.equal(JSON.parse(call(["findings","list","902","demo-concept"])).findings.filter(f=>f.summary.startsWith("Advice")).length,3);
 if(!multi){
   assert.equal(state().dev.attempts[0],2);
   assert.equal(state().dev.docReview.skipped,"routine-readme");
   const events=fs.readFileSync(join(dir,"logs/events.jsonl"),"utf8").trim().split("\n").map(JSON.parse);
   const runs=events.filter(e=>e.type==="check.completed" && e.data.check==="regression");
   assert.deepEqual(runs.map(e=>e.data.exit_code),delivery==="local"?[1,0,0]:[0,0]);
   assert.ok(runs.every(e=>e.duration_ms>=0));
   // Validate ran 3 times (initial STOP:validate, DEFECT=1, post-repair pass) — NOT a 4th time after doc-only commit.
   assert.equal(fs.readFileSync(join(tmp,"validate-calls"),"utf8").trim().split("\n").length,3);
 }
 assert.match(fs.readFileSync(result.deliveries[0].report,"utf8"),/README.md/);
 assert.equal(result.action,"cleanup");assert.equal(result.deliveries.length,repos.length);
 assert.ok(result.deliveries.every(d=>fs.readFileSync(d.map,"utf8").includes("Test coverage")));
 assert.ok(result.deliveries.every(d=>delivery==="local" ? d.ci==="not-run" && !d.ready : d.ci==="passed" && d.ready));
 assert.equal(state().phase,"P8");
 for(const r of repos)assert.equal(git(r.path,"log","-1","--pretty=%s").toString().trim(),"base");
 call(run,false);
 for(const r of repos)git(r.path,"merge","--ff-only","proj/"+project);
 assert.equal(JSON.parse(call(run)).action,"done");
 assert.equal(state().lifecycle,"shipped");
 assert.equal(JSON.parse(call(run)).action,"done");
 }
 console.log("dev-run "+delivery+": ok");
} finally {fs.rmSync(tmp,{recursive:true,force:true});}
