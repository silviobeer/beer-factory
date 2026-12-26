import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { deliver } from "../skills/beerfac_4-dev/scripts/dev-delivery.mjs";

const root = mkdtempSync(join(tmpdir(), "dev-delivery-"));
const project = "PROJ-902-demo", dir = join(root, project);
const workspace = {id:"api", path:root, branch:"proj/" + project, base:"abc"};
const args = {flows:[{title:"API",before:"Old",after:"New",files:["src/api.js"]}],project, dir, workspace, factory:join(root,"factory"), head:"def"};
const put = (name, value) => writeFileSync(join(root,name),value,{mode:0o755});
const log = () => readFileSync(join(root,"calls"),"utf8");
Object.assign(process.env, {FACTORY_ENV:"/dev/null", HOME:root, PATH:root + ":" + process.env.PATH});
delete process.env.FACTORY_DEV_PUBLISH;
delete process.env.FACTORY_DOCS_DIR;
delete process.env.FACTORY_PROJECTS_DIR;

try {
  mkdirSync(join(dir,"3-4_plan"),{recursive:true});
  put("git", `#!/bin/bash
set -eu
echo "$*" >>calls
case "$1" in
  remote) if [[ "$*" == *--push* && -f redirected ]]; then echo other; else echo https://example.org/team/api.git; fi;;
  diff) if [[ "$*" == *--numstat* ]]; then printf "2\\t1\\tsrc/api.js\\0"; else printf "M\\0src/api.js\\0"; fi;;
  rev-parse) echo def;;
  symbolic-ref) echo proj/PROJ-902-demo;;
  merge-base|check-ref-format|status) ;;
  ls-remote) if [[ "$4" == refs/heads/main ]]; then echo abc; elif [[ -f pushed ]]; then echo def; fi;;
  push) [[ "$*" == "push origin def:refs/heads/proj/PROJ-902-demo" ]] && touch pushed;;
  *) exit 20;;
esac
`);
  put("factory", `set -eu
echo "$*" >>calls
case "$1 $2" in
  "render pr") echo "Generated report";;
  "check ci") [[ "$5" == def && "$FACTORY_DEV_STRICT_CI" == 1 ]] || exit 22
    if [[ -f drift ]]; then touch changed; fi
    if [[ -f failed ]]; then exit 2; fi;;
  *) exit 21;;
esac
`);
  const fake = `#!/bin/bash
set -eu
echo "$*" >>calls
case "$1 $2" in
  "pr list"|api*)
    if [[ ! -f draft ]]; then echo '[]'; exit; fi
    sha=def; draft=true
    if [[ -f ready ]]; then draft=false; fi
    if [[ -f changed ]]; then sha=other; fi
    if [[ "$1" == pr ]]; then
      printf '[{"number":7,"body":"Generated report","url":"review","state":"OPEN","headRefOid":"%s","headRefName":"proj/PROJ-902-demo","baseRefName":"main","isCrossRepository":false,"isDraft":%s}]' "$sha" "$draft"
    else
      printf '[{"iid":7,"description":"Generated report","web_url":"review","state":"opened","sha":"%s","source_branch":"proj/PROJ-902-demo","target_branch":"main","source_project_id":2,"target_project_id":2,"draft":%s}]' "$sha" "$draft"
    fi;;
  "pr create"|"mr create") [[ "$*" == *--draft* ]] && touch draft;;
  "pr ready"|"mr update") touch ready;;
  *) exit 23;;
esac
`;
  put("gh",fake);
  put("glab",fake);
  const local = await deliver(args);
  assert.equal(local.ci,"not-run");
  assert.match(readFileSync(local.map,"utf8"), /src\/api.js/);
  assert.match(readFileSync(local.report,"utf8"),/Generated report/);
  assert.doesNotMatch(log(),/ls-remote|push |create |check ci/);
  for (const mode of ["github","gitlab"]) {
    const request = {...args,mode};
    put(project + "/3-4_plan/dev.json", JSON.stringify({delivery:mode,repos:[{id:"api",base:"main",origin:"https://example.org/team/api.git"}]}));
    for (const name of ["pushed","draft","ready","calls"]) rmSync(join(root,name),{force:true});
    await assert.rejects(deliver(request),/FACTORY_DEV_PUBLISH/);
    process.env.FACTORY_DEV_PUBLISH=mode;
    put("redirected","");
    await assert.rejects(deliver(request),/destination/);
    assert.ok(!existsSync(join(root,"pushed")));
    rmSync(join(root,"redirected"));
    put("failed","");
    await assert.rejects(deliver(request),/check ci/);
    rmSync(join(root,"failed"));
    put("drift","");
    await assert.rejects(deliver(request),/Revision changed/);
    for (const name of ["drift","changed"]) rmSync(join(root,name));
    assert.equal((await deliver({...request,draftOnly:true})).ready,false);
    assert(!existsSync(join(root,"ready")));
    assert.equal((await deliver(request)).ready,true);
    assert.equal((await deliver(request)).ci,"passed");
    assert.equal(log().match(/^push /gm).length,1);
    assert.equal(log().match(/ create /g).length,1);
    assert.equal(log().match(/^(pr ready|mr update)/gm).length,1);
    assert.doesNotMatch(log(),/^merge |^(pr|mr) merge /m);
  }
  console.log("test-dev-delivery: ok");
} finally {
  rmSync(root,{recursive:true,force:true});
}
