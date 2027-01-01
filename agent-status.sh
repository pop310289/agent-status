#!/bin/sh
# agent-status 1.1.0 | Local Git reviews, live agent status, skills and weekly reports
# Desktop dashboard for browser windows 1200px or wider.
# Run with sh agent-status.sh [--serve] [NEW_DIRECTORY]
# Preview the files with sh agent-status.sh --list
# Self-test with sh agent-status.sh --check
# Requires macOS or Linux, Python 3.10+ and Git 2.38+. See the embedded README below.
# Installs offline with no sudo, network download, global configuration or remote.
# Optional extras are Herdr for isolated Mac checks and Node.js 18+ for CLI reports.
# All source files and the Octicons notice are included verbatim.
set -eu
command -v python3 >/dev/null 2>&1 || { echo "Python 3.10+ required" >&2; exit 1; }
exec python3 -IB -c 'import argparse
import hashlib
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

parser = argparse.ArgumentParser(prog="agent-status.sh", description="Install the local agent-status dashboard and Git review workflow.")
parser.add_argument("folder", nargs="?", default="agent-status", help="New directory to create (default ./agent-status)")
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--serve", action="store_true", help="Start the read-only loopback server after installation")
mode.add_argument("--list", action="store_true", help="Show the file list without creating a workspace")
mode.add_argument("--check", action="store_true", help="Exercise the installer in a temporary directory")
args = parser.parse_args()
if sys.version_info < (3, 10) or os.name != "posix":
    sys.exit("Use Python 3.10+ on macOS or Linux.")
if not shutil.which("git"):
    sys.exit("Git 2.38+ is required.")
os.umask(0o077)
payload = sys.stdin.buffer.read()
if hashlib.sha256(payload).hexdigest() != "0602b9bc774d93e9b9470cc4a3bd09624a201257bef11705af95067255402153":
    sys.exit("Incomplete or changed installer. Check the original raw file and its line endings.")
if args.list:
    names = sorted(entry.split("\n", 1)[0] for entry in payload.decode("utf-8").split("@@AGENT_STATUS_FILE@@ ")[1:])
    print(f"agent-status 1.1.0 · {len(names)} bundled files", *names, sep="\n")
    print("Also generated locally · .git/ and local-view/{index,monitor}.html")
    print("Fresh directory only. No remote, global install or automatic job launch.")
    sys.exit(0)
# Keep the install separate from any outer repository, hook scripts or credential helpers.
env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "PYTHON"))}
env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_ATTR_NOSYSTEM="1",
           GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")
version = subprocess.check_output(["git", "--version"], env=env, text=True)
v = re.search(r"git version (\d+)\.(\d+)", version)
if not v or tuple(map(int, v.groups())) < (2, 38):
    sys.exit("Git 2.38+ is required to test merge trees.")

def install(path):
    target = path.expanduser().absolute()
    if target.is_symlink() or target.exists():
        sys.exit("Destination exists. Pick a new folder. Nothing was changed.")
    target.mkdir(mode=0o700)
    print("Installing agent-status in", target, flush=True)
    for entry in payload.decode("utf-8").split("@@AGENT_STATUS_FILE@@ ")[1:]:
        name, content = entry.split("\n", 1)
        if not re.fullmatch(r"[A-Za-z0-9_./-]+", name) or Path(name).is_absolute() or ".." in Path(name).parts:
            sys.exit("Invalid payload path")
        out = target / name
        out.parent.mkdir(parents=True, exist_ok=True)
        with out.open("xb") as f:
            f.write(content.encode("utf-8"))

    def call(*command):
        subprocess.run(command, check=True, cwd=target, env=env)
    call("git", "init", "-q", "--template=", "-b", "main")
    call("git", "config", "--local", "user.name", "agent-status")
    call("git", "config", "--local", "user.email", "agent-status@localhost")
    call("git", "add", "--", "README.md", ".gitignore", "docs", "skills", "dispatch.py", "pr.py", "monitor.py", "serve.py", "forge", "relay")
    call("git", "-c", "core.hooksPath=/dev/null", "commit", "-qm", "Initialize agent-status")
    call(sys.executable, "-B", "pr.py", "verify")
    call(sys.executable, "-B", "pr.py", "view")
    if subprocess.check_output(["git", "status", "--porcelain"], env=env, cwd=target):
        sys.exit("Unexpected workspace changes")
    if args.check:
        print("Verified the installer, local Git ledger and HTML export.")
        return
    print("Open", (target / "local-view/index.html").as_uri())
    print("To refresh or start live mode, first run\n  cd " + shlex.quote(str(target)))
    print("  python3 -B pr.py view\n  python3 -B serve.py")
    if args.serve:
        sys.stdout.flush()
        os.chdir(target)
        os.execve(sys.executable, [sys.executable, "-B", "serve.py"], env)

try:
    if args.check:
        with tempfile.TemporaryDirectory(prefix="agent-status-test-") as root:
            install(Path(root) / "workspace")
    else:
        install(Path(args.folder))
except (OSError, subprocess.CalledProcessError) as error:
    sys.exit(f"Installation stopped. {error}")
' "$@" <<'END_AGENT_STATUS_SOURCE_1_1_0'
@@AGENT_STATUS_FILE@@ README.md
# agent-status

A local Git workspace and read-only dashboard for teams of coding agents. No account, model, server or package download is required to get started. The installer creates a new workspace and one initial commit. All work and reviews stay on this computer.

## What gets installed

Run `sh agent-status.sh --list` to inspect the inventory without installing. Use `sh agent-status.sh --check` for a disposable self-test. Run `sh agent-status.sh my-dashboard` to create a new directory. Existing directories are left alone. There is no in-place upgrade.

The shell carries all the source. Python and the local Git executable handle reviews, planning, export and optional serving. HTML, CSS and JavaScript implement the desktop interface. No compiler, background service, telemetry or automatic update is installed. Herdr and Node are optional tools you supply separately.

The default dashboard is a static file with embedded assets and a connection policy of `none`. Optional live mode binds to IPv4 loopback only and reads local status from the same origin. No remote is configured. The app disables Git transport for its own operations. Your separate shell and other software retain their own access.

Ordinary PR checks require a network restriction. They use sandbox-exec on macOS or unshare with a separate network namespace on Linux. If isolation is unavailable or denied, the check cannot run unrestricted. The optional Herdr check uses a private local socket. Only run trusted commands and review changes to the tools themselves. These restrictions leave filesystem access and other local services outside their guarantees.

## Open the dashboard

Use a desktop browser window at least 1200 pixels wide. Narrower windows retain the same layout with horizontal scrolling.

Open `local-view/index.html` in a browser. Run `python3 -B pr.py view` to refresh the snapshot after editing input files. The browser supports file search, diffs, review receipts, daily activity and weekly reports. Dates use Taipei time.

For live status run `python3 -B serve.py` and open the printed loopback URL. While visible, Swarm, Brain and Experiments check for new data every ten seconds. Refresh the page for changes to code, reviews, project metrics and skills. Stop with Ctrl-C. This server is intended for a trusted, single-user computer.

## Plan a handoff

Open Skills and choose Dispatch guide or Example plan. The [guide](docs/dispatch.md) covers assignment, verification and lessons learned. The [example](docs/dispatch-example.json) is hypothetical. It creates no jobs or sample results.

```sh
python3 -B dispatch.py skills
python3 -B dispatch.py check docs/dispatch-example.json
```

The seven local guides cover [lead decisions](skills/dispatch-lead/SKILL.md), [routing](skills/skill-router/SKILL.md), [shared findings](skills/shared-brain/SKILL.md), [decision records](skills/decision-trace/SKILL.md), [PR workflow](skills/agent-status/SKILL.md), [regressions](skills/regression-guardian/SKILL.md) and [progress](skills/task-progress-review/SKILL.md). They are project files. Nothing is copied into an agent's global skill directory.

## Start a review

Use Git 2.38 or later and Python 3.10 or later on macOS or Linux. From the installed checkout run

```sh
python3 -B pr.py new maker first-change
```

Commit the change in the path printed by that command. Return to the original checkout and inspect the diff. These commands submit the branch and check the proposed merge.

```sh
git diff main...agent/maker/first-change
python3 -B pr.py submit agent/maker/first-change "First change" -m "Describe expected behavior"
python3 -B pr.py check 1 -- git diff --check HEAD^ HEAD
python3 -B pr.py show 1
```

The sample checks whitespace only. Use a meaningful test command before accepting work. See [the review workflow](skills/agent-status/SKILL.md) for approvals, holds, rechecks and merges. A reviewer label is a local convention. It does not authenticate the person.

The optional `--herdr` check requires Herdr and sandbox-exec on macOS. It runs the reviewed command offline in a temporary session and records cleanup. A worktree and a network restriction do not isolate your local files from code under test. Inspect commands and patches before running them. Logs, arguments and diffs can appear in Git history and the local dashboard. Never include credentials or publish the generated view.

## Connect your team

- Swarm displays recorded PR events by default. For job dependencies, guidance, scoped memory and experiment results, write a validated `.agent-status/swarm.json` from your own scheduler. See [the feed format](docs/swarm.md). The dashboard does not launch paid agents.
- Skills indexes tracked `skills/NAME/SKILL.md` files. For project-specific skills use `skills/PROJECT/NAME/SKILL.md`, where PROJECT is a registered project ID.
- Contributions uses first-parent commit dates on main. Select a day to open its week. Insights shows recorded check duration, pass rate and completed merges. Missing observations stay empty.
- For a custom project, save a JSON file matching the example below outside this workspace. Replace the example with your own measurements. Import with `python3 -B monitor.py import /path/to/metrics.json`. The same ID can be updated with `--replace`. Run `python3 -B pr.py view` afterward.

```json
{"id":"parser","name":"Parser","metrics":[
  {"id":"duration","name":"Test duration","unit":"s","better":"lower",
   "description":"Wall time of the standard test suite.",
   "points":[{"at":"2025-01-06T12:00:00+08:00","label":"Run 1","value":12,"source":"run-1"}]}
]}
```

Use the browser for exports or install Node.js 18+ separately for CLI chart and weekly exports.

```sh
python3 -B monitor.py list
python3 -B monitor.py weekly agent-status --week "$(date +%F)"
```

## Storage

The review ledger lives on the local `herdr/ledger` branch. Keep the repository and its sibling worktrees private. The installer sets a local placeholder author for the new repository only. Set your preferred identity with `git config --local user.name` and `git config --local user.email` in this checkout. To back up work, preserve the Git refs and the separate local `.agent-status` and `.herdr-monitor` inputs. Generated files in `local-view` and `monitor-output` can be rebuilt. No remote is configured by the installer.

The bundled Octicons have their own [MIT license](forge/OCTICONS-LICENSE.txt).
@@AGENT_STATUS_FILE@@ .gitignore
/local-view/
/monitor-output/
/.agent-status/
/.herdr-monitor/
__pycache__/
*.py[cod]
.DS_Store
.env
.env.*
*.pem
*.key
@@AGENT_STATUS_FILE@@ skills/agent-status/SKILL.md
---
name: agent-status
description: Coordinate local agent worktrees, collect test receipts, review the exact merge tree and report project status.
---

# agent-status

Work in the installed repository. For concurrent changes, start with the [dispatch plan](../../docs/dispatch.md) and verify ownership before creating worktrees. Start with `python3 -B pr.py list` and `python3 -B pr.py verify`. Look for ongoing work, review relevant prior failures and choose a change with a measurable outcome. Assign each writer a distinct worktree and reviewer.

1. From the main checkout run `python3 -B pr.py new maker topic`. Share the printed worktree path, goal, allowed files and acceptance command with the maker.
2. Inspect the maker's commit on `agent/maker/topic`. Keep credentials, private data, command output and generated reports out of the patch. Submit with `python3 -B pr.py submit agent/maker/topic "Title" -m "Scope and test plan"`.
3. Read the patch before executing anything. From main run `python3 -B pr.py check N -- COMMAND ARG...` with an explicitly reviewed command. On a compatible Mac with Herdr, add `--herdr` before the separator for a disposable session. Treat checks as trusted local code.
4. Have a different reviewer examine `python3 -B pr.py show N`, the full head SHA, changed code and test results. Use `hold N -m "Reason"` for regressions. After amendments, run `refresh N -m "Change"` and repeat the check.
5. For an accepted change, record the actual reviewer with `python3 -B pr.py approve N --by reviewer --head FULL_SHA -m "Evidence"`. With authorization, run `python3 -B pr.py merge N` and `python3 -B pr.py verify`.
6. Run `python3 -B pr.py view`. Report the PR number, tested revision, failures and unmeasured cases. Separate work in progress from merged work. Never infer a pass from missing data.

For live run exports read `docs/swarm.md`. Use `python3 -B monitor.py list` before selecting project metrics. Preserve failed experiments in the next snapshot.
@@AGENT_STATUS_FILE@@ docs/swarm.md
# Swarm, Brain and Experiments

Swarm shows work and job dependencies. Brain records scoped lessons and their evidence. Experiments compares two measurements within a round. Select a project and round to move between related records.

## Add records

Save a UTF-8 JSON object in `.agent-status/swarm.json` at the repository root and refresh the local view. This is the only optional input for these tabs. Leave it absent or blank to show up to 500 recent pull request events instead. Each historical entry uses an event type, PR number, time and recorded check outcome where available. Historical events do not count as active jobs. An explicit empty object clears all three sections.

The following example describes a proposed comparison. Replace the labels with information you have permission to share. Only include statuses and measurements supported by your records.

```json
{
  "guide": {
    "id": "guide-1",
    "title": "Check the new parser",
    "status": "issued",
    "basisRound": 1,
    "summary": "Compare both versions using the same inputs."
  },
  "runs": [{
    "id": "run-1",
    "title": "Parser checks",
    "guideId": "guide-1",
    "status": "queued",
    "round": 1,
    "agents": [
      {"id": "prepare", "title": "Prepare inputs", "status": "queued"},
      {"id": "review", "title": "Compare outputs", "status": "queued", "after": ["prepare"]}
    ]
  }],
  "brain": [{
    "id": "note-1",
    "title": "Keep the input set fixed",
    "status": "candidate",
    "round": 1,
    "scope": "Parser comparison",
    "summary": "Record input versions alongside each measurement."
  }],
  "experiments": [{
    "id": "trial-1",
    "title": "Parser comparison",
    "status": "pending",
    "round": 1,
    "metrics": [{"label": "Elapsed time", "unit": "ms", "better": "lower"}]
  }]
}
```

## Input contract

All sections are optional. Use one `guide` object or null, and arrays for `runs`, `brain` and `experiments`. The optional `at` timestamp identifies the reading. Its default is the file modification time. Use ISO 8601 timestamps including seconds and a time zone, such as `2026-01-15T09:00:00Z`.

Every section record needs `id`, `title` and `status`. Set `project` to a lowercase letter followed by lowercase letters, digits or hyphens. It defaults to `agent-status`. Use the same positive integer `round` and project for related records. Rounds go up to 999999. Each project can have one experiment per round.

| Section | Status | Other fields |
| --- | --- | --- |
| Guide | issued, acknowledged, reported | basisRound, summary, issuedAt, ackAt, reportedAt |
| Run | recorded, reserved, queued, running, passed, failed, cancelled, stale, unknown | guideId, source, reservedAt, startedAt, endedAt, digest, agents |
| Brain | recorded, verified, avoid, withdrawn, candidate | summary, scope, source, skills, evidence, linkedMemoryCount |
| Experiment | recorded, pending, passed, failed, hold | round required. Optional summary, source, released, aLabel, bLabel, metrics |

- Each job in `agents` needs an ID unique to the run, title and run status. Optional fields are `skill` (ID), `provider`, `at` and `after` (a list of predecessor IDs in this run). Cycles and unknown predecessors are rejected. A run digest is a lowercase SHA-256 hex string.
- Brain `skills` contains IDs. Use short plain labels for `source` and `evidence` entries. A link count records references, regardless of whether anyone reused a lesson. Mark retracted advice as withdrawn.
- Each metric needs a `label`. Optional fields are `unit`, finite numbers `a` and `b`, and `better` set to lower, higher or neutral. Use null for missing measurements. Set `released` to true, false or null for unknown.
- Use distinct IDs in each project and section. IDs start with a letter and use ASCII letters, digits, hyphens or underscores. IDs and project keys have a 64-character limit. Avoid the reserved names all, constructor and prototype.
- Use plain, single-line text. Keep labels within 160 characters, summaries within 800, and units within 32. Omit paths, URLs, markup, shell commands, credentials, contact information and personal identifiers. Review the export yourself before sharing it. Automated validation cannot recognize every sensitive detail.
- Maximum input size is 1 MiB. Each array section allows 500 rows. Each run allows 64 jobs, each experiment 64 metrics, and each Brain record 32 skills and 32 evidence labels. Unknown fields, duplicate JSON keys, symbolic links and invalid nonempty files fail validation. Correct the file and refresh.

## Refresh and handoff

An offline snapshot makes no requests. On a served page explicitly marked `data-live`, these tabs check the adjacent generated feed every ten seconds while visible. Stale readings hide live totals. The dashboard never starts jobs or writes to the source file.

Choose **Draft guidance** to prepare a topic, observed evidence, next experiment and guardrail. Download the JSON draft, check the project and any guide and basis references, then hand it to the lead yourself. The draft is a separate handoff document. Keep it out of the feed input.
@@AGENT_STATUS_FILE@@ pr.py
#!/usr/bin/env python3
"""Manage local pull requests in agent-status. Git stores the review ledger on herdr/ledger."""
import argparse, datetime as dt, fcntl, json, os, re, subprocess as sp, sys, tempfile, hashlib
from pathlib import Path
from relay.check import SENSITIVE
from forge.offline import git_argv, local_env, offline_check
ROOT=Path(__file__).resolve().parent
LED='refs/heads/herdr/ledger'
def require(ok,why):
 if not ok:raise ValueError(why)
def git(*args,data=None,cwd=ROOT,ok=True):
 p=sp.run(git_argv(cwd,*args),input=data,capture_output=True,env=local_env())
 if ok and p.returncode:raise ValueError((p.stderr or p.stdout).decode(errors='replace').strip()[:2000])
 return p.stdout.decode('utf-8',errors='replace').rstrip() if p.returncode==0 else None
def now():return dt.datetime.now().astimezone().isoformat(timespec='seconds')
def rev(branch):return git('rev-parse','--verify','refs/heads/'+branch)
def main():return rev('main')
def clean():
 require(git('symbolic-ref','HEAD')=='refs/heads/main','Switch to main before merging.')
 require(not git('status','--porcelain'),'Resolve uncommitted changes on main before merging.')
def ancestor(a,b):return git('merge-base','--is-ancestor',a,b,ok=False) is not None
def slug(k):return re.fullmatch('[a-z][a-z0-9_-]{0,47}',k)
def snapshot():
 ref=git('rev-parse','--verify',LED,ok=False)
 if ref is None:
  require(not git('rev-parse','--verify','refs/remotes/origin/herdr/ledger',ok=False),'The local ledger branch is missing. Run git branch herdr/ledger origin/herdr/ledger first.')
  return None,[]
 return ref,json.loads(git('show',ref+':pulls.json'))
def store(ref,prs,changed,title):
 data=json.dumps(prs,ensure_ascii=False,sort_keys=True,indent=2).encode()+b'\n'
 obj=git('hash-object','-w','--stdin',data=data)
 tree=git('mktree',data=f'100644 blob {obj}\tpulls.json\n'.encode())
 # Keep submitted heads and test commits reachable even if an agent branch is deleted.
 parents=['-p',ref] if ref else []
 # Every store mutates exactly one PR. Earlier objects remain parents of ref.
 for oid in (changed['head'],(changed.get('check') or {}).get('trial'),changed.get('merge')):
  if oid and oid not in parents and not (ref and ancestor(oid,ref)):parents+=['-p',oid]
 commit=git('commit-tree',tree,*parents,'-m',title)
 git('update-ref',LED,commit,ref or '0'*len(commit))
 return commit
def current(p):
 require(p['state'] not in ('merged','closed'),'You cannot modify a closed or merged pull request.')
 require(rev(p['branch'])==p['head'],'The agent branch changed. Run refresh and check again.')
 require(not ancestor(p['head'],main()),'This commit is already on main. Review the branch history.')
def preview(p):
 current(p);base=main()
 tree=git('merge-tree','--write-tree',base,p['head'])
 require(re.fullmatch('[0-9a-f]{40,64}',tree),'Resolve merge conflicts before checking this pull request.')
 return base,tree
def record(p,kind,**values):
 p['events'].append(dict(at=now(),kind=kind,head=p['head'],**values))
def attempt(p,argv,herdr=False):
 require(argv,'Supply a check command you have reviewed.')
 base,tree=preview(p)
 trial=git('commit-tree',tree,'-p',base,'-p',p['head'],'-m','Local test of PR #'+str(p['id']))
 with tempfile.TemporaryDirectory(prefix='agent-status-review-') as td:
  path=Path(td)/'preview';receipt=Path(td)/'receipt.json'
  git('worktree','add','--quiet','--detach',path,trial)
  try:
   run=offline_check(argv) if not herdr else [sys.executable,'-B',str(ROOT/'relay/check.py'),'--repo',str(path),'--out',str(receipt),'--',*argv]
   cp=sp.run(run,cwd=path,capture_output=True,timeout=180,env=local_env(),stdin=sp.DEVNULL)
   out=cp.stdout+cp.stderr; meta={}
   valid=git('rev-parse','HEAD',cwd=path)==trial and not git('status','--porcelain',cwd=path)
   if herdr:
    valid=valid and receipt.is_file()
    if receipt.is_file():
     raw=receipt.read_bytes();meta=json.loads(raw)
     meta['receiptSHA256']=hashlib.sha256(raw).hexdigest()
     meta['receiptWire']=raw.decode('utf-8')
     valid=valid and meta.get('head')==trial==meta.get('final_head') and meta.get('cleanup') is True and meta.get('server_gone') is True and meta.get('exit_code')==0 and meta.get('argv')==argv
   valid=bool(valid and cp.returncode==0)
   log=out.decode(errors='replace')
   if SENSITIVE.search(log):log='[redacted]'
   result=dict(base=base,tree=tree,trial=trial,argv=argv,code=cp.returncode,ok=valid,herdr=herdr,
    proof=meta,log=log[-6000:],logSHA256=hashlib.sha256(out).hexdigest())
  finally:git('worktree','remove','--force',path)
 return result
def proof_check(v,passed=True):
 require(not passed or (v['ok'] and v['code']==0),'The check did not pass.')
 if not v['herdr']:return
 receipt=dict(v['proof'])
 digest=receipt.pop('receiptSHA256',None)
 wire=receipt.pop('receiptWire',None)
 if wire is None:
  # v1 stored sorted JSON. Rebuild its original serialization for byte-level verification.
  keys='argv cleanup stdout exit_code session socket pid workspace pane cwd head status final_head server_gone'.split()
  wire=json.dumps({k:receipt[k] for k in keys},ensure_ascii=False,indent=2)+chr(10)
 require(json.loads(wire)==receipt,'The Herdr receipt differs from the recorded data.')
 raw=wire.encode()
 require(digest==hashlib.sha256(raw).hexdigest(),'The Herdr receipt digest does not match.')
 require(receipt.get('cleanup') is True and receipt.get('server_gone') is True and
         receipt.get('exit_code')==v['code'] and receipt.get('argv')==v['argv'] and
         receipt.get('head')==v['trial']==receipt.get('final_head'),'The Herdr receipt does not match the recorded check.')
def validated(p):
 base,tree=preview(p);q=p.get('check') or {}
 require(q.get('ok') and q['tree']==tree and q['base']==base,'The latest check is missing, failed, or outdated. Run check again.')
 proof_check(q)
 require(p['state'] in ['tested','approved'],'This pull request has no check ready for approval.')
 return base,tree
def cli():
 parser=argparse.ArgumentParser(description=__doc__);op=parser.add_subparsers(dest='cmd',required=True)
 n=op.add_parser('new',help='Create an agent branch and worktree from main')
 n.add_argument('agent',help='Agent name');n.add_argument('topic',help='Short task name')
 s=op.add_parser('submit',help='Open a pull request for an agent branch')
 s.add_argument('branch',help='Branch named agent/<name>/<topic>');s.add_argument('title')
 s.add_argument('-m','--note',required=True,help='Summary of the proposed change')
 actions={
  'check':'Test the proposed merge with a reviewed command',
  'approve':'Record an independent review of the checked commit',
  'merge':'Merge the approved revision into main',
  'hold':'Pause a pull request and clear its approval',
  'close':'Close a pull request without merging',
  'refresh':'Update the head commit and clear previous checks and approvals',
  'show':'Show the pull request record and change summary',
 }
 for action,summary in actions.items():
  c=op.add_parser(action,help=summary,description=summary)
  c.add_argument('id',type=int,help='Pull request number')
  if action in ('approve','hold','close','refresh'):c.add_argument('-m','--note',required=True,help='Reason for this action')
  if action=='approve':
   c.add_argument('--by',required=True,help='Reviewer name, different from the submitting agent')
   c.add_argument('--head',required=True,help='Full hash of the reviewed commit')
  if action=='check':
   c.add_argument('--herdr',action='store_true',help='Run the check in a Herdr session')
   c.epilog='Append -- COMMAND [ARG ...] to specify the check to run.'
 op.add_parser('list',help='List local pull requests')
 op.add_parser('verify',help='Verify ledger records, check receipts and merge commits')
 op.add_parser('view',help='Build the read-only dashboard in local-view')
 args=sys.argv[1:];i=args.index('--') if '--' in args else len(args)
 a=parser.parse_args(args[:i]);cmd=a.cmd
 if cmd=='check':
  require(not SENSITIVE.search(" ".join(args[i+1:])), "Remove sensitive arguments before checking a pull request.")
 require(cmd=='check' or len(args)==i,'Only check accepts a command after --.')
 require(Path(git('rev-parse','--show-toplevel')).resolve()==ROOT,'Run this tool from the root of its own Git repository.')
 with open(Path(git('rev-parse','--path-format=absolute','--git-common-dir'))/'agent-status.lock','a') as lock:
  fcntl.flock(lock,fcntl.LOCK_EX)
  ref,prs=snapshot()
  if cmd=='view':
   from forge.view import export
   export(prs,ref);return
  for p in prs:
   if p['state']=='merging':
    if ancestor(p['merge'],main()):
     p['state']='merged';record(p,'merged',merge=p['merge'],recovered=True)
    else:
     p['state']='hold';record(p,'hold',note='Merge interrupted. Inspect main before running check again.')
    ref=store(ref,prs,p,'Recover PR #'+str(p['id']))
  if cmd=='list':
   if not prs:print('No pull requests yet.')
   for p in prs:print('#%s  %-10s  %-12s  %s  %s'%(p['id'],p['state'],p['agent'],p['head'][:9],p['title']))
   return
  if cmd=='verify':
   for idx,p in enumerate(prs,1):
    require(idx==p['id'] and git('cat-file','-t',p['head'])=='commit','The pull request ID or head commit is missing or invalid.')
    if p.get('check') and p['check'].get('proof',{}).get('receiptSHA256') and p['check']['proof'].get('cleanup'):
     proof_check(p['check'],False)
    if p['state']=='merged':
     v=p['check'];q=p['approval']
     proof_check(v)
     check=next(e for e in reversed(p['events']) if e['kind']=='check')
     approve=next(e for e in reversed(p['events']) if e['kind']=='approve')
     require(all(check[k]==value for k,value in v.items()) and all(approve[k]==value for k,value in q.items()),'The check or approval differs from its recorded event.')
     require(q['base']==v['base'] and check['head']==p['head'] and q['by']!=p['agent'] and q['head']==p['head'] and q['tree']==v['tree'],'The approval does not match the checked revision or reviewer requirements.')
     require(git('show','-s','--format=%P %T',p['merge'])==f"{v['base']} {p['head']} {v['tree']}" and ancestor(p['merge'],main()),'The recorded merge does not match the checked commits and tree on main.')
     require(git('show','-s','--format=%P %T',v['trial'])==git('show','-s','--format=%P %T',p['merge']),'The trial and merge commits have different parents or trees.')
    elif p['state']!='closed':require(not ancestor(p['head'],main()),'The head of an open pull request is already on main.')
   print('OK',len(prs),'PRs,',sum(p['state']=='merged' for p in prs),'verified merges');return
  if cmd=='new':
   require(slug(a.agent) and slug(a.topic),'Start each name with a lowercase letter. Use up to 48 lowercase letters, digits, hyphens or underscores.')
   dest=ROOT.parent/(ROOT.name+'-work')/(a.agent+'-'+a.topic)
   git('worktree','add','-b',f'agent/{a.agent}/{a.topic}',dest,main());print(dest);return
  if cmd=='submit':
   parts=a.branch.split('/')
   require(len(parts)==3 and parts[0]=='agent' and all(map(slug,parts[1:])),'Use a branch named agent/<name>/<topic>.')
   require(not any(p['branch']==a.branch and p['state'] not in ('merged','closed') for p in prs),'This branch already has an open pull request.')
   head=rev(a.branch);base=main();parent=git('merge-base',base,head)
   require(not ancestor(head,base) and git('diff','--name-only',parent,head),'This branch has no changes to submit.')
   p=dict(id=len(prs)+1,agent=parts[1],title=a.title,branch=a.branch,head=head,fork=parent,state='open',events=[])
   record(p,'open',note=a.note,base=base);prs.append(p)
  else:
   require(1<=a.id<=len(prs),'Pull request not found.');p=prs[a.id-1]
   if cmd=='show':
    print(json.dumps(p,ensure_ascii=False,indent=2));print(git('diff','--stat',p['fork'],p['head']));return
   require(p['state'] not in ('merged','closed'),'This pull request is closed or merged.')
   if cmd=='refresh':
    q=rev(p['branch']);require(q!=p['head'] and not ancestor(q,main()),'The branch has no new commit to review.')
    p.update(head=q,fork=git('merge-base',main(),q),state='open',approval=None,check=None);record(p,'refresh',note=a.note)
   elif cmd in ('close','hold'):
    p.update(state='closed' if cmd=='close' else 'hold',approval=None)
    record(p,p['state'],note=a.note)
   elif cmd=='check':
    current(p);require(args[i+1:],'Provide a reviewed check command after --.')
    p.update(state='checking',check=None,approval=None);record(p,'checking',base=main())
    ref=store(ref,prs,p,'Start check #'+str(p['id']))
    try:r=attempt(p,args[i+1:],a.herdr)
    except (ValueError,OSError,sp.SubprocessError,KeyboardInterrupt) as exc:
     r=dict(base=main(),ok=False,code=125,herdr=a.herdr,argv=args[i+1:],proof={},log=str(exc)[:1024] or 'Check interrupted.')
    p.update(state='tested' if r['ok'] else 'failed',check=r,approval=None)
    record(p,'check',**r)
    print(r['log'][-1200:])
   elif cmd=='approve':
    base,tree=validated(p)
    require(a.head==p['head'],'Pass the full reviewed commit hash to --head.')
    require(slug(a.by) and a.by!=p['agent'],'Supply a valid reviewer name different from the submitting agent.')
    approval=dict(by=a.by,tree=tree,note=a.note,base=base)
    record(p,'approve',**approval)
    p.update(state='approved',approval=dict(approval,head=p['head']))
   elif cmd=='merge':
    clean();base,tree=validated(p)
    require(p['state']=='approved' and p['approval']['head']==p['head'] and p['approval']['tree']==tree,'This revision needs approval from a separate reviewer.')
    title=f"Merge local PR #{p['id']} from {p['branch']}\n\n{p['title']}\n\nReviewed-by: {p['approval']['by']}\nTested-tree: {tree}"
    sha=git('commit-tree',tree,'-p',base,'-p',p['head'],'-m',title)
    p.update(state='merging',merge=sha);record(p,'merging',merge=sha)
    ref=store(ref,prs,p,'Prepare merge #'+str(p['id']))
    require(main()==base and rev(p['branch'])==p['head'],'The base or agent branch changed. Merge stopped.')
    git('merge','--ff-only','--no-edit',sha)
    require(main()==sha,'The tip of main does not match the prepared merge.')
    p['state']='merged';record(p,'merged',merge=sha)
  saved=store(ref,prs,p,f"{cmd} PR #{p['id']} · {p['title']}")
  print('#',p['id'],p['state'],p.get('merge') or p['head'])
  if (ROOT/'local-view/index.html').exists():
   try:
    from forge.view import export
    export(prs,saved)
   except Exception as exc: print('Git saved the change. Run view to rebuild the page.',exc,file=sys.stderr)
  if cmd=='check' and not p['check']['ok']:raise SystemExit(1)
if __name__=='__main__':
 try:cli()
 except (ValueError,OSError,sp.SubprocessError) as exc:sys.exit('Stopped · '+str(exc))
@@AGENT_STATUS_FILE@@ monitor.py
#!/usr/bin/env python3
"""List project metrics and export charts and weekly reports for agent-status."""
import argparse
from datetime import date
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from forge import portfolio
from pr import snapshot
from forge.offline import local_env

ROOT = Path(__file__).resolve().parent
STORE = ROOT / ".herdr-monitor"

# User data goes through stdin only. Use the exact same renderer as the local view.
RENDER = """
const Weekly = require('./forge/weekly.js')
const {project, ids, day, type, weekly} = JSON.parse(require('fs').readFileSync(0, 'utf8'))
const charts = ids.map(id => Weekly.chart(project, id, day, type))
const result = {period: Weekly.period(day), charts}
if (weekly) {
  result.html = Weekly.report(project, ids, day, type)
  result.markdown = Weekly.markdown(project, ids, day)
}
process.stdout.write(JSON.stringify(result))
"""


def encode(obj):
    return (json.dumps(obj, indent=2, ensure_ascii=False, allow_nan=False) + "\n").encode()


def latest(project):
    # portfolio normalizes all timestamps to Taipei local time.
    return max((p["at"][:10] for m in project["metrics"] for p in m["points"]), default=None)


def directory(path):
    if path.is_symlink() or ".." in path.parts:
        raise ValueError(f"Unsafe output directory {path}")
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    return path


def import_project(path, replace, catalog):
    project = portfolio.load_project(path)
    key = project["id"]
    target = STORE / f"{key}.json"
    if key in catalog:
        if not target.is_file() or portfolio.load_project(target)["id"] != key:
            raise ValueError(f"Cannot replace built-in project {key}.")
        if not replace:
            raise ValueError(f"{key} already exists. Use --replace to update it.")
    directory(STORE)
    # Publish a complete file. On first import, two writers cannot clobber each other.
    fd, tmp = tempfile.mkstemp(dir=STORE)
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(encode(project))
            out.flush()
            os.fsync(out.fileno())
        portfolio.load_project(tmp)  # Normalization can increase the file size.
        if key in catalog:
            os.replace(tmp, target)
        else:
            os.link(tmp, target)
    finally:
        Path(tmp).unlink(missing_ok=True)
    print(f"Imported {key} · {target}")
    print("Run python3 -B pr.py view to refresh the local dashboard.")


def render(project, ids, day, kind, weekly):
    node = shutil.which("node") or "/usr/local/bin/node"
    request = dict(project=project, ids=ids, day=day, type=kind, weekly=weekly)
    proc = subprocess.run([node, "-e", RENDER], cwd=ROOT, env=local_env(), input=encode(request),
                          capture_output=True, timeout=45)
    if proc.returncode:
        raise ValueError("Chart rendering failed.\n" + proc.stderr.decode(errors="replace")[:1000])
    return json.loads(proc.stdout)


def publish(args, project, revision):
    day = args.week if args.week is not None else latest(project)
    if not day or not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", day):
        raise ValueError("Use --week YYYY-MM-DD to select a week.")
    date.fromisoformat(day)
    metrics = {m["id"]: m for m in project["metrics"]}
    weekly = args.cmd == "weekly"
    if weekly:
        ids = list(metrics) if args.metrics is None else [i.strip() for i in args.metrics.split(",")]
    else:
        ids = [args.metric]
    if not ids or len(ids) != len(set(ids)) or not all(i in metrics for i in ids):
        raise ValueError("Choose distinct metric IDs from this project. Run list to see the available IDs.")

    selected = dict(project, metrics=[metrics[i] for i in ids])
    result = render(selected, ids, day, args.type, weekly)
    period = result["period"]
    start = date.fromisoformat(period["start"]).isoformat()
    files = {"input.json": encode(selected)}
    for key, svg in zip(ids, result["charts"], strict=True):
        files[f"{key}.svg"] = svg.encode()
    if weekly:
        files["weekly.html"] = result["html"].encode()
        files["weekly.md"] = result["markdown"].encode()

    manifest = dict(project=project["id"], command=args.cmd, type=args.type, day=day,
                    timezone="Asia/Taipei", period=period, ledger=revision, metrics=ids,
                    points={i: len(metrics[i]["points"]) for i in ids},
                    sources=sorted({p["source"] for i in ids for p in metrics[i]["points"]}),
                    sha256={name: hashlib.sha256(data).hexdigest() for name, data in files.items()})
    files["manifest.json"] = encode(manifest)
    root = directory(args.out)
    folder = directory(directory(root / project["id"]) / start)
    prefix = "weekly" if weekly else f"chart-{ids[0]}"
    run = Path(tempfile.mkdtemp(prefix=f"{prefix}-{args.type}-", dir=folder))
    try:
        for name, data in files.items():
            with (run / name).open("xb") as out:
                out.write(data)
    except OSError:
        shutil.rmtree(run, ignore_errors=True)
        raise
    print(f'{project["name"]} · {start} – {period["end"]} · Asia/Taipei')
    for name in files:
        print(run / name)
    return run


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="cmd", required=True)
    commands.add_parser("list", help="Show projects, latest observation dates and metrics")
    add = commands.add_parser("import", allow_abbrev=False, help="Validate and import a project JSON file")
    add.add_argument("file", type=Path, help="Path to the project JSON file")
    add.add_argument("--replace", action="store_true", help="Replace an imported project with the same ID")
    for name, help_text in [("chart", "Export one metric as SVG"), ("weekly", "Export a weekly report as HTML, Markdown and SVG")]:
        command = commands.add_parser(name, help=help_text)
        command.add_argument("project", help="Project ID shown by list")
        if name == "chart":
            command.add_argument("metric", help="Metric ID shown by list")
        else:
            command.add_argument("--metrics", metavar="ID,ID", help="Comma-separated metric IDs. Defaults to all metrics.")
        command.add_argument("--week", metavar="YYYY-MM-DD", help="Any day in the reporting week. Defaults to the latest observation date.")
        command.add_argument("--type", choices=["line", "bar"], default="line", help="Chart type. Defaults to line.")
        command.add_argument("--out", type=Path, default=ROOT / "monitor-output", help="Output directory. Defaults to monitor-output.")

    args = parser.parse_args(argv)
    try:
        revision, prs = snapshot()
        catalog = {p["id"]: p for p in portfolio.projects(prs)}
        if args.cmd == "list":
            for key, p in catalog.items():
                print(f'{key} · {p["name"]} · {latest(p) or "No observations yet"}')
                for metric in p["metrics"]:
                    print(f'  {metric["id"]} · {metric["name"]} {metric["unit"]}'.rstrip())
        elif args.cmd == "import":
            import_project(args.file, args.replace, catalog)
        elif args.project in catalog:
            return publish(args, catalog[args.project], revision)
        else:
            raise ValueError("Unknown project. Run list to see the available projects.")
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
@@AGENT_STATUS_FILE@@ serve.py
"""Serve the read-only dashboard on this computer. Ctrl-C stops the server."""
import argparse
import os
import stat
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

import pr
from forge import swarm_feed
from forge.offline import local_env

ROOT = Path(__file__).resolve().parent
PAGES = {"/local-view/index.html": "index.html", "/local-view/monitor.html": "monitor.html"}


def html(name):
    folder = ROOT / "local-view"
    if folder.is_symlink():
        raise ValueError("Invalid view directory")
    with os.fdopen(os.open(folder / name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            raise ValueError("Invalid view file")
        return f.read().replace(b"connect-src 'none';", b"connect-src 'self';", 1).replace(b'<html lang="en">', b'<html lang="en" data-live>', 1)


class Dashboard(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        port = self.server.server_port
        if (self.headers.get("Host") not in (f"127.0.0.1:{port}", f"localhost:{port}")
                or self.headers.get("Sec-Fetch-Site") in ("cross-site", "same-site")):
            return self.send_error(403)
        path = urlsplit(self.path).path
        if path in ("/", "/local-view/"):
            self.send_response(302)
            self.send_header("Location", "/local-view/index.html")
            self.end_headers()
            return
        try:
            if path == "/local-view/swarm.json":
                blob = swarm_feed.encode(swarm_feed.build(ROOT, pr.snapshot()[1]))
                mime = "application/json"
            elif path in PAGES:
                blob = html(PAGES[path])
                mime = "text/html"
            else:
                return self.send_error(404)
        except (ValueError, OSError, subprocess.SubprocessError):
            return self.send_error(503, "Check the local source and regenerate the view")
        self.send_response(200)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Content-Length", str(len(blob)))
        self.end_headers()
        self.wfile.write(blob)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=0, help="Use a specific local port")
    args = parser.parse_args()
    os.umask(0o077)
    subprocess.run([sys.executable, "-B", "pr.py", "view"], cwd=ROOT, env=local_env(), check=True)
    with ThreadingHTTPServer(("127.0.0.1", args.port), Dashboard) as server:
        print(f"http://127.0.0.1:{server.server_port}/local-view/index.html#swarm", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
@@AGENT_STATUS_FILE@@ relay/check.py
"""Run one explicit local argv in a disposable Herdr session on macOS."""
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import threading


PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
CONFIG = """[terminal]
default_shell = "/bin/sh"
shell_mode = "non_login"
[update]
version_check = false
manifest_check = false
"""
OFFLINE = """(version 1)(allow default)(deny network*)
(allow network* (local unix-socket (subpath "{home}"))
                (remote unix-socket (subpath "{home}")))"""
SENSITIVE = re.compile(
    r'(?i)(?:authorization|bearer\s+|(?:password|secret|token|api[_-]?key)["\x27]?\s*[:=]'
    r'|--(?:password|secret|token|api[_-]?key)\b|sk-[a-z0-9_-]{15,}|gh[pousr]_[a-z0-9]+'
    r'|-----BEGIN .*PRIVATE KEY|://[^/\s]+:[^/\s]+@)'
)
STOP = threading.Event()
QUIET = dict(stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def environment(home):
    return dict(HOME=str(home), TMPDIR=str(home), PATH=PATH, SHELL="/bin/sh",
                LANG="en_US.UTF-8", HERDR_CONFIG_PATH=str(home / "config.toml"),
                GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null",
                GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1")


def snapshot(repo, env):
    def git(*args):
        return subprocess.check_output(
            ["/usr/bin/git", "--no-optional-locks", "--no-pager",
             "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", *args],
            cwd=repo, env=env, timeout=10, **QUIET).decode(errors="replace")

    if git("rev-parse", "--show-toplevel").removesuffix("\n") != str(repo):
        raise ValueError("expected Git worktree root")
    # Even a read-only status can invoke clean/process filters.
    keys = git("config", "--name-only", "--list").lower().splitlines()
    if any(k.startswith("filter.") for k in keys):
        raise ValueError("Git filters are unsupported")
    return dict(cwd=str(repo), head=git("rev-parse", "--verify", "HEAD").strip(),
                status=git("status", "--porcelain=v1", "--branch", "--ignore-submodules=all"))


def worker():
    home = Path.cwd()
    if os.getenv("HERDR_ENV") != "1" or Path.home() != home or not home.name.startswith("relay-"):
        raise RuntimeError("wrong session")
    job = json.loads((home / "job.json").read_text())
    if (os.getenv("HERDR_WORKSPACE_ID") != job["workspace"]
            or os.getenv("HERDR_PANE_ID") != job["pane"]):
        raise RuntimeError("wrong pane")
    repo = Path(job["repo"])
    env = environment(home)
    for key in ("HERDR_ENV", "HERDR_PANE_ID", "HERDR_WORKSPACE_ID", "HERDR_TAB_ID"):
        env[key] = os.environ[key]
    result = dict(exit_code=125, stdout="")
    try:
        result.update(snapshot(repo, env))
        proc = subprocess.run(job["argv"], cwd=repo, env=env, stdout=subprocess.PIPE,
                              timeout=90, **QUIET)
        result.update(exit_code=proc.returncode, stdout=proc.stdout.decode(errors="replace"))
        result["final_head"] = snapshot(repo, env)["head"]
    except subprocess.TimeoutExpired:
        result.update(exit_code=124, error="timeout")
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        result.update(error=type(exc).__name__)
    (home / "result.tmp").write_text(json.dumps(result))
    (home / "result.tmp").rename(home / "result.json")


def run(home, repo, record):
    name = home.name
    sock = home / ".config" / "herdr" / "sessions" / name / "herdr.sock"
    (home / "config.toml").write_text(CONFIG)
    shutil.copyfile(__file__, home / "worker.py")
    cli = ["/usr/bin/sandbox-exec", "-p", OFFLINE.format(home=home),
           shutil.which("herdr", path=PATH) or "herdr", "--session", name]
    opts = dict(cwd=home, env=environment(home), **QUIET)
    server = subprocess.Popen([*cli, "server"], start_new_session=True,
                              stdout=subprocess.DEVNULL, **opts)
    record.update(session=name, socket=str(sock), pid=server.pid)
    identity = None

    def invoke(*args):
        if (server.poll() is not None or identity is None or not stat.S_ISSOCK(identity.st_mode)
                or sock.resolve(strict=True) != sock or not os.path.samestat(identity, sock.lstat())):
            raise RuntimeError("private socket lost")
        return subprocess.check_output([*cli, *args], timeout=6, **opts)

    try:
        deadline = time.monotonic() + 10
        while not sock.is_socket():
            if server.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError("private server failed")
            if STOP.wait(.05):
                raise KeyboardInterrupt
        identity = sock.lstat()
        raw = invoke("workspace", "create", "--cwd", str(home), "--no-focus")
        root = json.loads(raw)["result"]["root_pane"]
        record.update(workspace=root["workspace_id"], pane=root["pane_id"])
        job = dict(repo=str(repo), argv=record["argv"], workspace=record["workspace"], pane=record["pane"])
        (home / "job.json").write_text(json.dumps(job))
        if STOP.is_set():
            raise KeyboardInterrupt
        invoke("pane", "run", record["pane"], shlex.join([sys.executable, "-IB", "worker.py", "--worker"]))
        deadline = time.monotonic() + 150
        while not (home / "result.json").exists():
            if server.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError("no worker response")
            if STOP.wait(.05):
                raise KeyboardInterrupt
        record.update(json.loads((home / "result.json").read_text()))
    finally:
        try:
            invoke("server", "stop")
            server.wait(timeout=4)
        except (RuntimeError, OSError, subprocess.SubprocessError):
            server.terminate()
            try:
                server.wait(timeout=4)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait(timeout=4)
        record["server_gone"] = server.poll() is not None


def interrupted(signum, frame):
    STOP.set()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.command[:1] != ["--"] or len(args.command) < 2 or not args.command[1]:
        parser.error("pass -- followed by an explicit local command")
    if SENSITIVE.search(" ".join(args.command)):
        parser.error("do not pass credentials")
    os.umask(0o077)
    for sig in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        signal.signal(sig, interrupted)
    repo = args.repo.resolve(strict=True)
    if os.path.lexists(args.out) or not args.out.parent.is_dir():
        parser.error("use a new receipt path in an existing folder")
    receipt = dict(argv=args.command[1:], cleanup=False, stdout="", exit_code=125)
    try:
        with tempfile.TemporaryDirectory(dir="/tmp", prefix="relay-") as folder:
            home = Path(folder).resolve()
            run(home, repo, receipt)
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError, KeyboardInterrupt) as exc:
        receipt["error"] = type(exc).__name__
    receipt["cleanup"] = bool(receipt.get("server_gone") and not os.path.lexists(receipt["socket"])
                              and not os.path.lexists(home))
    for field in ("stdout", "status", "cwd"):
        if SENSITIVE.search(receipt.get(field, "")):
            receipt[field] = "[redacted]"
    with args.out.open("x") as output:
        json.dump(receipt, output, ensure_ascii=False, indent=2)
        output.write("\n")
    if not receipt["cleanup"] or ("error" in receipt and not receipt["exit_code"]):
        return 125
    code = receipt["exit_code"]
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    if sys.argv[1:] == ["--worker"]:
        worker()
    else:
        sys.exit(main())
@@AGENT_STATUS_FILE@@ relay/__init__.py
"""Local agent-status relay modules."""
@@AGENT_STATUS_FILE@@ forge/__init__.py
"""Local agent-status forge modules."""
@@AGENT_STATUS_FILE@@ forge/view.py
"""Export Git and review objects to a local, read-only browser. No web server."""
import json, subprocess as sp, datetime, os, re
from pathlib import Path
from .portfolio import TAIPEI, projects
from . import swarm_feed
from .offline import local_env, git_argv
ROOT=Path(__file__).resolve().parents[1]
def command(*args,stdin=None):
 return sp.check_output(git_argv(ROOT,*args),input=stdin,env=local_env())
def git(*args):return command(*args).decode('utf-8','replace').rstrip()
def files(head):
 rows=[]
 for item in command('ls-tree','-rlz',head).decode().split('\0'):
  if not item:continue
  meta,name=item.split('\t',1);mode,kind,oid,size=meta.split()
  if kind!='blob' or mode=='120000' or not re.fullmatch(r'[\w/ +.@()=-]+',name):continue
  rows.append(dict(path=name,sha=oid,size=int(size)))
 text=[z for z in rows if z['size']<240000 and not z['path'].lower().endswith(('.png','.jpg','.i32','.f32','.npz'))]
 blob=command('cat-file','--batch',stdin=''.join(z['sha']+'\n' for z in text).encode())
 offset=0
 for f in text:
  line=blob.index(b'\n',offset)+1
  end=line+f['size']
  raw=blob[line:end]
  if b'\0' not in raw:f['text']=raw.decode('utf-8','replace')
  offset=end+1
 return rows
def write(path,b):
 tmp=path.with_suffix('.'+str(os.getpid())+'.tmp')
 with tmp.open('xb') as f:f.write(b)
 os.replace(tmp,path)
def batched_diff(rows, flag):
 # A colon-prefixed line cannot be a numstat or patch line. git diff-tree
 # passes non-object input through, letting even empty patches retain a slot.
 marker=b':agent-status-section\n'
 feed=b''.join(marker+(p['head']+' '+p['fork']+'\n').encode('ascii') for p in rows)
 raw=command('diff-tree','-r','--stdin','--no-commit-id','--no-ext-diff',
             '--no-textconv','--no-renames','--no-color',flag,stdin=feed)
 sections=re.split(rb'(?m)^:agent-status-section\n',raw)
 if sections[0] or len(sections)!=len(rows)+1:
  raise ValueError('Unexpected Git diff boundaries. Aborting export.')
 return sections[1:]

def enrich(prs, refs):
 if not prs:return
 if not all(re.fullmatch(r'(?:[0-9a-f]{40}|[0-9a-f]{64})',p[k]) for p in prs for k in ('head','fork')):
  raise ValueError('Invalid pull request revision.')
 heads=list(dict.fromkeys(p['head'] for p in prs))
 log=command('log','--no-walk=unsorted','--stdin','--format=%H%x09%an',
             stdin=('\n'.join(heads)+'\n').encode('ascii'))
 authors=dict(line.decode('utf-8','replace').split('\t',1) for line in log.split(b'\n') if line)
 for start in range(0,len(prs),32):
  rows=prs[start:start+32]
  stats=batched_diff(rows,'--numstat')
  patches=batched_diff(rows,'--binary')
  for pr,stat,raw in zip(rows,stats,patches):
   pr['author']=authors[pr['head']]
   pr['stats']=[]
   for line in stat.decode('utf-8','replace').rstrip('\n').split('\n'):
    if line:
     a,d,path=line.split('\t',2)
     pr['stats'].append([int(a) if a.isdigit() else 0,int(d) if d.isdigit() else 0,path])
   pr['diff']=raw[:600000].decode('utf-8','replace')
   pr['cut']=len(raw)>600000
   pr['current']=refs.get(pr['branch'])
   for rec in [pr.get('check'),*pr['events']]:
    if rec and 'proof' in rec:rec['proof'].pop('receiptWire',None)

def export(prs,ledger,*,out=None):
 if out is None:out=ROOT/'local-view'
 out.mkdir(mode=0o700,exist_ok=True)
 if out.is_symlink():raise ValueError('Refusing a symlink as the output directory')
 head=git('rev-parse','main')
 rows=files(head)
 commits=[]
 for line in git('log','--first-parent','--format=%H%x09%aI%x09%an%x09%s',head).splitlines():
  oid,when,author,title=line.split('\t',3)
  commits.append(dict(id=oid,time=when,author=author,title=title))
 # Last mainline change per path. A merge is included only when the file
 # actually changed relative to its first parent. Renames count as adds.
 last={}
 for line in git('log','--format=commit:%H','--first-parent','--diff-merges=first-parent',
                 '--no-renames','--name-only',head).splitlines():
  if line.startswith('commit:'):oid=line[7:]
  elif line:last.setdefault(line,oid)
 for row in rows:row['last']=last.get(row['path'])
 tags=[dict(name=name,id=git('rev-parse','refs/tags/'+name+'^{commit}'))
       for name in git('tag','--merged',head).splitlines()]
 wanted={'main',*(p['branch'] for p in prs)}
 refs={}
 for pair in git('for-each-ref','--format=%(refname:strip=2)%09%(objectname)','refs/heads/').splitlines():
  name,oid=pair.split('\t')
  if name in wanted:refs[name]=oid
 branches=[dict(name=name,id=oid) for name,oid in refs.items()]
 enrich(prs,refs)
 assets={}
 data=dict(tags=tags,branches=branches,projects=projects(prs),head=head,ledger=ledger,prs=prs,files=rows,assets=assets,commits=commits,
   at=datetime.datetime.now(TAIPEI).isoformat(timespec='seconds'))
 data['swarm']=swarm_feed.build(ROOT,prs)
 def asset(name):
  return (ROOT/'forge'/name).read_text(encoding='utf-8')
 def embed(value):
  # Keep even hostile labels in the JSON literal, outside executable markup.
  return json.dumps(value,ensure_ascii=False,separators=(',',':'),allow_nan=False).replace('<',r'\u003c')
 shared=''.join('<script>'+asset(f)+'</script>\n' for f in ('weekly.js','monitor.js'))
 common=asset('shell.js').replace('__OCTICONS__',embed(json.loads(asset('octicons.json'))))
 template=asset('ui.html').replace('__CSS__',asset('repository.css')+'\n'+asset('monitor.css')+'\n'+asset('discovery.css')+'\n'+asset('swarm.css'))
 def page(name, payload, code):
  # Inject data last. Text in commits and source files must never act as a template.
  parts=template.split('__SHARED_SCRIPTS__')
  assert len(parts)==2
  return (parts[0]+shared+parts[1].replace('__APP__',
   'const '+name+'='+embed(payload)+'\n'+common+'\n'+code,1)).encode()
 write(out/'index.html',page('D',data,'\n'.join(asset(f) for f in ('repository.js','discovery.js','library.js','contributions.js','swarm.js','reviews.js'))))
 # Standalone reports have no source files, diffs or ledger content.
 write(out/'monitor.html',page('M',dict(projects=data['projects'],at=data['at']),asset('monitor-shell.js')))
 print(out/'index.html')
@@AGENT_STATUS_FILE@@ forge/portfolio.py
"""Local, offline project metrics. Sources are display strings, never opened as URLs."""
import json
import math
import re
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TAIPEI = timezone(timedelta(hours=8))


def _text(value, field, limit, *, empty=False):
    if (not isinstance(value, str) or len(value) > limit or
            (not empty and not value.strip()) or
            re.search(r'[<>\x00-\x1f\x7f-\x9f\ud800-\udfff\u2028-\u202e\u2066-\u2069]', value)):
        raise ValueError(f'Use a single line of up to {limit} characters for {field}.')
    return value.strip()


def _id(value):
    if not isinstance(value, str) or len(value) > 64 or not re.fullmatch(r'[a-z0-9]+(?:-[a-z0-9]+)*', value):
        raise ValueError('Use 1–64 lowercase letters or digits for id, with optional hyphens between groups.')
    return value


def _at(value):
    if not isinstance(value, str) or not re.fullmatch(
            r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]{1,6})?(?:Z|[+-](?:[01][0-9]|2[0-3]):[0-5][0-9])', value):
        raise ValueError('Use an ISO 8601 timestamp with a time zone for at.')
    try:
        return datetime.fromisoformat(value.replace('Z', '+00:00')).astimezone(TAIPEI)
    except (ValueError, OverflowError) as exc:
        raise ValueError('The timestamp in at is invalid or out of range.') from exc


def _fields(obj, required, optional=()):
    if not isinstance(obj, dict) or not required <= obj.keys() <= required.union(optional):
        raise ValueError('Unexpected or missing fields. Required fields include ' + ', '.join(sorted(required)))


def _point(row):
    _fields(row, {'at', 'label', 'value', 'source'}, {'note'})
    v = row['value']
    if v is not None and not (type(v) is int and abs(v) <= 2**53 - 1 or type(v) is float and math.isfinite(v)):
        raise ValueError('Use a finite number or null for value. Integers must fit within the safe JavaScript range.')
    source = _text(row['source'], 'source', 512)
    if any(part in ('', '.', '..') or not re.fullmatch(r'[\w. @+()-]+', part) or part != part.strip()
           for part in source.split('/')):
        raise ValueError('Use a relative path or run ID for source.')
    return dict(at=_at(row['at']).isoformat(), label=_text(row['label'], 'label', 96),
                value=v, source=source, note=_text(row.get('note', ''), 'note', 1000, empty=True))


def validate_project(obj):
    """Return a normalized independent copy. Distinct labels may share a timestamp."""
    _fields(obj, {'id', 'name', 'metrics'})
    pid = _id(obj['id'])
    if not pid[0].isalpha() or pid in ('all', 'constructor', 'prototype'):
        raise ValueError('Use an unreserved project ID starting with a letter.')
    if not isinstance(obj['metrics'], list) or not obj['metrics']:
        raise ValueError('The metrics array must contain at least one metric.')
    metrics = {}
    for m in obj['metrics']:
        _fields(m, {'id', 'name', 'unit', 'better', 'description', 'points'})
        mid = _id(m['id'])
        if mid in metrics:
            raise ValueError(f'Duplicate metric ID {mid}.')
        if m['better'] not in ('lower', 'higher', 'neutral'):
            raise ValueError('Set better to lower, higher or neutral.')
        if not isinstance(m['points'], list):
            raise ValueError('The points field must be an array.')
        points = [_point(p) for p in m['points']]
        if len({(p['at'], p['label']) for p in points}) != len(points):
            raise ValueError(f'Metric {mid} has duplicate observations with the same timestamp and label.')
        points.sort(key=lambda p: p['at'])
        metrics[mid] = dict(id=mid, name=_text(m['name'], 'name', 96),
                            unit=_text(m['unit'], 'unit', 32, empty=True), better=m['better'],
                            description=_text(m['description'], 'description', 1000), points=points)
    return dict(id=_id(obj['id']), name=_text(obj['name'], 'name', 96), metrics=list(metrics.values()))


def _unique(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError('The JSON contains duplicate field names.')
    return obj


def load_project(path):
    path = Path(path)
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 8 * 1024 * 1024:
        raise ValueError('Choose a regular local JSON file no larger than 8 MiB.')
    try:
        return validate_project(json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=_unique))
    except (ValueError, RecursionError) as exc:
        raise ValueError(f'Could not read {path.name} ({exc})') from exc


def _ledger(prs):
    checks, merges = [], []
    for pr in prs:
        start = None
        attempt = 0
        number = pr['id']
        for event in pr.get('events', []):
            kind = event['kind']
            if kind == 'checking':
                start = _at(event['at'])
            elif kind == 'check':
                attempt += 1
                at = _at(event['at'])
                elapsed = (at - start).total_seconds() if start and at >= start else None
                checks.append((at, number, attempt, elapsed, event['ok'] is True, event.get('herdr')))
                start = None
            elif kind == 'merged':
                merges.append((_at(event['at']), number))

    def point(at, label, value, note):
        return dict(at=at.isoformat(), label=label, value=value, note=note,
                    source='herdr/ledger/pulls.json')

    durations, rates, totals = [], [], []
    successes = 0
    for n, (at, number, attempt, elapsed, ok, herdr) in enumerate(sorted(checks), 1):
        label = f'PR #{number}' + (f' · Attempt {attempt}' if attempt > 1 else '')
        result = ('Herdr' if herdr else 'Local') + (' check passed.' if ok else ' check failed.')
        durations.append(point(at, label, elapsed, result + (' No valid start time.' if elapsed is None else '')))
        successes += ok
        rates.append(point(at, label, 100 * successes / n, f'{result} {successes}/{n} checks passed to date.'))
    for count, (at, number) in enumerate(sorted(merges), 1):
        totals.append(point(at, f'PR #{number}', count, 'Pull request merged.'))
    return validate_project(dict(id='agent-status', name='agent-status', metrics=[
        dict(id='check-seconds', name='Check duration', unit='s', better='neutral', points=durations,
             description='Elapsed seconds from the start to the end of each check, including worktree setup and cleanup. Test scope varies.'),
        dict(id='check-pass', name='Cumulative pass rate', unit='%', better='higher', points=rates,
             description='Share of completed checks that passed. Each retry counts separately. Pull requests still require review.'),
        dict(id='merged-count', name='Merged pull requests', unit='PRs', better='neutral', points=totals,
             description='Running total of completed pull request merges in the ledger. Direct commits and historical imports are excluded.')]))


def projects(prs):
    """List the local review ledger first, followed by registered projects."""
    found = {}
    for folder in (ROOT / 'metrics', ROOT / '.herdr-monitor'):
        if folder.is_symlink() or (folder.exists() and not folder.is_dir()):
            raise ValueError(f'Invalid metrics directory {folder.name}.')
        for path in sorted(folder.glob('*.json')):
            project = load_project(path)
            pid = project['id']
            if pid == 'agent-status' or pid in found:
                raise ValueError(f'Reserved or duplicate project ID {pid}.')
            found[pid] = project
    return [_ledger(prs), *found.values()]
@@AGENT_STATUS_FILE@@ forge/swarm_feed.py
"""Build a read-only dashboard from one explicit export or historical PR events."""
from datetime import datetime, timezone
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import stat
import unicodedata

SCHEMA = 'herdr.swarm/1'
DEFAULT = 'agent-status'
LIMIT = 1024 * 1024
JOBS = 'recorded reserved queued running passed failed cancelled stale unknown'
SECRET = re.compile(r'(?i)sk-(?:proj-|ant-|[a-z0-9]{16})|gh[pousr]_|github_pat_|xox[baprs]-|AKIA[A-Z0-9]{16}|-----BEGIN|bearer\s|(?:api[_ -]?key|password|token|secret)\s*[:=]')
RESERVED = ('all', 'constructor', 'prototype')


def encode(data):
    return json.dumps(data, separators=(',', ':'), ensure_ascii=False, allow_nan=False).encode()


def require(ok):
    if not ok:
        raise ValueError('Invalid swarm export. Check docs/swarm.md for the supported fields.')


def unique(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs))
    return result


def fields(value, allowed):
    require(isinstance(value, dict) and not (value.keys() - set(allowed.split())))


def sequence(value, maximum):
    require(isinstance(value, list) and len(value) <= maximum)
    return value


def label(value, maximum=160):
    require(isinstance(value, str) and 0 < len(value) <= maximum and value.strip() == value)
    require(not any(unicodedata.category(c).startswith('C') for c in value))
    require(not SECRET.search(value) and not re.search(r'[<>@\\$`|;&{}]|://|(?:^|\s)[~.]*\/|\.\./|\w/\w|^[-+]=', value))
    return value


def ident(value, project=False):
    pattern = r'[a-z][a-z0-9-]{0,63}' if project else r'[A-Za-z][A-Za-z0-9_-]{0,63}'
    require(isinstance(value, str) and re.fullmatch(pattern, value) and value not in RESERVED and not SECRET.search(value))
    return value


def number(value, minimum=1):
    require(type(value) is int and minimum <= value <= 999999)
    return value


def timestamp(value):
    require(isinstance(value, str) and re.fullmatch(
        r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?(?:Z|[+-]\d\d:[0-5]\d)', value))
    return datetime.fromisoformat(value.replace('Z', '+00:00')).astimezone(timezone.utc).isoformat(timespec='milliseconds')


def dates(item, keys):
    previous = ''
    for key in keys.split():
        if item.get(key) is not None:
            item[key] = timestamp(item[key])
            require(item[key] >= previous)
            previous = item[key]


def common(item, statuses, extra):
    fields(item, 'id project title status round ' + extra)
    ident(item.get('id'))
    label(item.get('title'))
    require(item.get('status') in statuses.split())
    ident(item.setdefault('project', DEFAULT), project=True)
    if item.get('round') is not None:
        number(item['round'])
    if 'summary' in extra:
        if 'summary' in item:
            label(item['summary'], 800)
        else:
            item['summary'] = ''
    if 'source' in extra:
        label(item.setdefault('source', 'Swarm export'))


def guide(item):
    common(item, 'issued acknowledged reported', 'basisRound summary issuedAt ackAt reportedAt')
    if item.get('basisRound') is not None:
        number(item['basisRound'])
    dates(item, 'issuedAt ackAt reportedAt')


def run(item):
    common(item, JOBS, 'guideId source reservedAt startedAt endedAt digest agents')
    if item.get('guideId') is not None:
        ident(item['guideId'])
    if item.get('digest') is not None:
        require(isinstance(item['digest'], str) and re.fullmatch('[a-f0-9]{64}', item['digest']))
    dates(item, 'reservedAt startedAt endedAt')
    require(not item.get('endedAt') or item['status'] not in ('running', 'queued', 'reserved'))
    pending = {}
    for job in sequence(item.setdefault('agents', []), 64):
        fields(job, 'id title status skill provider at after')
        key = ident(job.get('id'))
        require(key not in pending and job.get('status') in JOBS.split())
        label(job.get('title'))
        if job.get('skill') is not None:
            ident(job['skill'])
        if job.get('provider') is not None:
            label(job['provider'])
        dates(job, 'at')
        refs = sequence(job.setdefault('after', []), 64)
        pending[key] = {ident(ref) for ref in refs}
        require(len(refs) == len(pending[key]))
    done = set()
    while pending:
        ready = {key for key, refs in pending.items() if refs <= done}
        require(ready)
        done.update(ready)
        for key in ready:
            del pending[key]


def memory(item):
    common(item, 'recorded verified avoid withdrawn candidate', 'summary scope source skills evidence linkedMemoryCount')
    label(item.setdefault('scope', 'Project'))
    for name in sequence(item.setdefault('skills', []), 32):
        ident(name)
    for text in sequence(item.setdefault('evidence', []), 32):
        label(text)
    if 'linkedMemoryCount' in item:
        number(item['linkedMemoryCount'], 0)


def experiment(item):
    common(item, 'recorded pending passed failed hold', 'summary source released aLabel bLabel metrics')
    number(item.get('round'))
    label(item.setdefault('aLabel', 'Baseline'))
    label(item.setdefault('bLabel', 'Candidate'))
    require(item.get('released') is None or type(item['released']) is bool)
    for metric in sequence(item.setdefault('metrics', []), 64):
        fields(metric, 'label unit a b better')
        label(metric.get('label'))
        if metric.setdefault('unit', '') != '':
            label(metric['unit'], 32)
        require(metric.setdefault('better', 'neutral') in ('lower', 'higher', 'neutral'))
        for key in ('a', 'b'):
            v = metric.get(key)
            require(v is None or type(v) in (int, float) and abs(v) < 2**53 and math.isfinite(v))


def read_export(root):
    # Open each path component relative to a pinned directory, without following links.
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY
    base = os.open(root, flags)
    try:
        try:
            folder = os.open('.agent-status', flags, dir_fd=base)
        except FileNotFoundError:
            return None
    finally:
        os.close(base)
    try:
        try:
            fd = os.open('swarm.json', os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
        except FileNotFoundError:
            return None
    finally:
        os.close(folder)
    with os.fdopen(fd, 'rb') as stream:
        info = os.fstat(stream.fileno())
        require(stat.S_ISREG(info.st_mode) and info.st_size <= LIMIT)
        raw = stream.read(LIMIT + 1)
        require(len(raw) <= LIMIT)
    if not raw.strip():
        return None
    doc = json.loads(raw.decode('utf-8'), object_pairs_hook=unique)
    fields(doc, 'schema at guide runs brain experiments')
    require(doc.get('schema', SCHEMA) == SCHEMA)
    if 'at' in doc:
        doc['at'] = timestamp(doc['at'])
    else:
        doc['at'] = datetime.fromtimestamp(info.st_mtime, timezone.utc).isoformat(timespec='milliseconds')
    if doc.get('guide') is not None:
        guide(doc['guide'])
    for key, validate in [('runs', run), ('brain', memory), ('experiments', experiment)]:
        seen = set()
        for item in sequence(doc.setdefault(key, []), 500):
            validate(item)
            identity = (item['project'], item['id'])
            require(identity not in seen)
            seen.add(identity)
    rounds = [(row['project'], row['round']) for row in doc['experiments']]
    require(len(set(rounds)) == len(rounds))
    return doc


EVENTS = dict(open='Opened', refresh='Updated', checking='Check started', check='Check completed',
              approve='Approved', hold='Put on hold', merging='Merge started', merged='Merged', closed='Closed')


def history(prs):
    """Only event types, numeric IDs, check results and timestamps can cross over."""
    runs = []
    for pr in prs:
        n = pr.get('id')
        if type(n) is not int or n < 1:
            continue
        for index, event in enumerate(pr.get('events', []), 1):
            kind = event.get('kind')
            if kind not in EVENTS:
                continue
            try:
                when = timestamp(event.get('at'))
            except (ValueError, OverflowError):
                continue
            status = 'recorded'
            if kind == 'check' and type(event.get('ok')) is bool:
                status = 'passed' if event['ok'] else 'failed'
            title = EVENTS[kind]
            runs.append(dict(id=f'pr-{n}-{index}', project=DEFAULT, title=f'PR #{n} · {title}',
                             source='PR history', status=status, endedAt=when,
                             agents=[dict(id=kind, title=title, status=status, at=when, after=[])]))
    runs.sort(key=lambda row: row['endedAt'], reverse=True)
    return dict(runs=runs[:500], truncated=len(runs) > 500,
                at=datetime.now(timezone.utc).isoformat(timespec='milliseconds'))


def build(root: Path, prs: list):
    try:
        data = read_export(root)
    except (OSError, ValueError, RecursionError, OverflowError) as exc:
        raise ValueError('Cannot read the swarm export. Check docs/swarm.md.') from exc
    if data is None:
        data = history(prs)
    body = dict(schema=SCHEMA, unavailable=[], skipped=0, truncated=False, guide=None,
                runs=[], brain=[], experiments=[])
    body.update(data)
    at = body.pop('at')
    body['revision'] = sha256(encode(body)).hexdigest()
    body['at'] = at
    require(len(encode(body)) <= 2 * LIMIT)
    return body
@@AGENT_STATUS_FILE@@ forge/ui.html
<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; connect-src 'none'; base-uri 'none'; form-action 'none'">
<title>agent-status</title>
<style>__CSS__</style></head>
<body>
<a class="skip" href="#app">Skip to content</a>
<header></header>
<div class="wrap"><main id="app" tabindex="-1"></main><footer></footer></div>
<dialog id="finder" aria-label="Search repository"></dialog>
<dialog id="drawer" aria-label="Navigation"></dialog>
<div id="toast" role="status"></div>
__SHARED_SCRIPTS__
<script>
'use strict'
__APP__
</script></body></html>
@@AGENT_STATUS_FILE@@ forge/shell.js
const $=id=>document.getElementById(id)
const esc=v=>String(v??'').replace(/[&<>"']/g,x=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[x]))
const glyphs=__OCTICONS__
const icon=(name,w=16)=>`<svg class="${name==='file-directory-fill'?'folder':'octicon'}" width="${w}" height="${w}" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">${glyphs[name]||''}</svg>`
const mark=`<svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true"><circle cx="16" cy="16" r="16" fill="#1f2328"/><path d="M10 8v16m12-16v16M10 18l12-5" stroke="#fff" stroke-width="3" stroke-linecap="round"/><circle cx="22" cy="8" r="3.5" fill="#a5e6ff" stroke="#1f2328"/></svg>`
const avatar=(name,size=22)=>{
 let seed=129
 for(const char of String(name))seed=(seed*31+char.charCodeAt(0))>>>0
 const color=['#3474ad','#9870ca','#44835e','#cf7554','#786bdd','#377d86'][seed%6]
 let blocks=''
 for(let i=0;i<15;i++)if((seed>>i&1)||i===8){
  for(const j of new Set([i%3,4-i%3]))blocks+=`<rect x="${1+j}" y="${1+Math.floor(i/3)}" width="1" height="1"/>`
 }
 return `<svg class="avatar" aria-hidden="true" style="background:${color}20" width="${size}" height="${size}" viewBox="0 0 7 7" fill="${color}">${blocks}</svg>`
}
const smallNumber=n=>n===undefined?'':`<span class="count">${n}</span>`
const btn=(href,k,t,extra='')=>`<a class="btn ${extra}" href="${esc(href)}">${icon(k)}${esc(t)}</a>`
const ib=(id,k,title)=>`<button class="iconBtn" id="${id}" aria-label="${title}" title="${title}">${icon(k)}</button>`
const short=sha=>sha?.slice(0,7)||'—'
const stamp=t=>String(t||'').slice(0,16).replace('T',' ')
const date=t=>new Date(t).toLocaleDateString('en-US',{timeZone:'Asia/Taipei',year:'numeric',month:'short',day:'numeric'})
const tabs=[['code','code','Code'],['pulls','git-pull-request','Pull requests'],['swarm','workflow','Swarm'],['brain','stack','Brain'],['experiments','beaker','Experiments'],['actions','play','Actions'],['projects','project','Projects'],['monitor','graph','Insights'],['skills','book','Skills'],['contributions','calendar','Contributions']]
const views=[...tabs,['commits','history','Commits'],['branches','git-branch','Branches'],['tags','tag','Tags']]
const navLink=(key,glyph,text,active,path='',n)=>`<a class="tab" href="${path}#${key}" ${active===key?'aria-current="page"':''}>${icon(glyph)}${text}${smallNumber(n)}</a>`
const teamNav=(data,prefix)=>data.projects.map(p=>navLink('monitor/'+p.id,'project',esc(p.name),'',prefix)).join('')
function shell(data,lite=false){
 const prefix=lite?'index.html':''
 const h=document.querySelector('header')
 h.innerHTML=`<div class="topbar">
  ${ib('openMenu','three-bars','Open navigation')}
  <a class="mark" aria-label="agent-status home" href="${prefix}#code">${mark}</a>
  <div class="crumbs"><a href="${prefix}#projects">Local</a><span>/</span><a href="${prefix}#code"><b>agent-status</b></a>${icon('lock')}</div>
  <div class="spacer"></div>
  ${lite?btn('index.html#code','repo','Repository'):`<button class="headerSearch" id="openSearch" aria-label="Search or jump to">${icon('search')}<span>Type <kbd>/</kbd> to search</span></button>`}
  <span class="divider"></span>
  <a class="iconBtn" title="Pull requests" aria-label="Pull requests" href="${prefix}#pulls">${icon('git-pull-request')}</a>
  <a class="iconBtn" title="Review queue" aria-label="Review queue" href="${prefix}#queue">${icon('inbox')}</a>
  <button id="openProfile" aria-label="Local workspace">${avatar('agent-status',32)}</button>
 </div><div class="navrow"><nav id="tabs" aria-label="Repository">${tabs.map(([key,i,t])=>navLink(key,i,t,'',lite&&key==='monitor'?'':prefix,
    key==='skills'&&!lite?library.length:key==='pulls'&&!lite?data.prs.filter(x=>!['closed','merged'].includes(x.state)).length:undefined)).join('')}</nav></div>`
 const drawer=$('drawer')
 function open(profile){
  drawer.classList.toggle('rightSide',profile)
  drawer.innerHTML=`<div class="flex">${profile?avatar('agent-status',32):mark}<b>agent-status</b><span class="spacer"></span>${ib('closeMenu','x','Close navigation')}</div>
  ${profile?`<p class="muted">Read-only local snapshot<br>${stamp(data.at)} · Taipei</p>`:''}
  <div class="drawerNav">${views.map(([k,g,t])=>navLink(k,g,t,'',prefix)).join('')}<hr><h3>Project insights</h3>${teamNav(data,lite?'':prefix)}</div>`
  $('closeMenu').onclick=()=>drawer.close()
  drawer.showModal()
 }
 $('openMenu').onclick=()=>open(false)
 $('openProfile').onclick=()=>open(true)
 document.querySelector('footer').innerHTML=`${mark}<span>agent-status</span><span>Local snapshot · ${stamp(data.at)} Taipei</span><a href="${prefix}#commits">Commits</a><a href="${prefix}#projects">Projects</a><a href="${prefix}#code/forge%2FOCTICONS-LICENSE.txt">Octicons</a>`
}
function selectTab(key){
 for(const a of document.querySelectorAll('#tabs a')){
  if(a.hash==='#'+key)a.setAttribute('aria-current','page')
  else a.removeAttribute('aria-current')
 }
}
for(const dialog of document.querySelectorAll('dialog'))dialog.addEventListener('click',e=>{
 if(e.target.closest('a'))dialog.close()
 if(e.target!==dialog)return
 const r=dialog.getBoundingClientRect()
 if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)dialog.close()
})
function toast(t){$('toast').textContent=t;clearTimeout(toast.timer);toast.timer=setTimeout(()=>$('toast').textContent='',2200)}
async function copy(value){
 try{await navigator.clipboard.writeText(value);toast('Copied!')}
 catch{const el=document.createElement('textarea');el.value=value;document.body.append(el);el.select()
   const ok=document.execCommand('copy');el.remove()
   if(ok)toast('Copied!')
   else prompt('Copy this text',value)
 }
}
document.querySelector('.skip').addEventListener('click',e=>{e.preventDefault();$('app').focus()})
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-copy]')
 if(b)copy(b.dataset.copy)
 for(const d of document.querySelectorAll('details.menu[open]'))if(!d.contains(e.target)||e.target.closest('a'))d.open=false
})
document.addEventListener('keydown',e=>{
 if(e.key==='Escape')for(const d of document.querySelectorAll('details.menu[open]')){d.open=false;d.querySelector('summary').focus()}
})
@@AGENT_STATUS_FILE@@ forge/repository.js
const {files,prs,commits,projects}=D
const app=$('app')
const fileMap=new Map(files.map(r=>[r.path,r]))
const commitMap=new Map(commits.map(c=>[c.id,c]))
const fileDocs=items=>items.filter(([file])=>fileMap.has(file)).map(([file,text])=>link(file,text))
const routePart=value=>encodeURIComponent(String(value??''))
const downloadText=(name,text)=>{
 const a=document.createElement('a')
 const href=URL.createObjectURL(new Blob([text],{type:'text/plain;charset=utf-8'}))
 a.href=href
 a.download=name
 document.body.append(a)
 a.click()
 a.remove()
 setTimeout(()=>URL.revokeObjectURL(href),30000)
}
const count=(n,unit)=>n+' '+unit+(n===1?'':'s')
const link=(file,text)=>`<a href="#code/${encodeURIComponent(file)}">${esc(text)}</a>`
const crumb=path=>`<div class="filePath"><a href="#code">agent-status</a>${path.split('/').map((seg,i,a)=>`<span>/</span>${i===a.length-1?esc(seg):link(a.slice(0,i+1).join('/'),seg)}`).join('')}</div>`
const copyBtn=(value,title='Copy')=>`<button class="iconBtn bare" title="${esc(title)}" aria-label="${esc(title)}" data-copy="${esc(value)}">${icon('copy')}</button>`
const head=(title,other='')=>`<div class="sectionHeading flex"><h1>${title}</h1>${other}</div>`
const menu=(summary,body,extra='')=>`<details class="menu ${extra}"><summary class="btn">${summary}${icon('triangle-down',12)}</summary><div class="pop">${body}</div></details>`
const relative=t=>{
 if(!Number.isFinite(Date.parse(t)))return 'Time unavailable'
 const n=Math.floor((new Date(D.at)-new Date(t))/1000)
 if(n<0||n>=2592000)return date(t)
 if(n<60)return 'just now'
 if(n<3600)return count(Math.floor(n/60),'minute')+' ago'
 if(n<86400)return count(Math.floor(n/3600),'hour')+' ago'
 return count(Math.floor(n/86400),'day')+' ago'
}
const time=t=>`<time title="${esc(stamp(t))}">${esc(relative(t))}</time>`
const commitTitle=c=>{
 const pr=prs.find(p=>p.merge===c.id)
 return pr?`<a href="#pr/${routePart(pr.id)}">${esc(pr.title)} <span class="blue">(#${esc(pr.id)})</span></a>`:`<a href="#commits/${routePart(c.id)}">${esc(c.title)}</a>`
}
const marked=p=>!['merged','closed','hold','failed'].includes(p.state)&&
 ((p.current&&p.current!==p.head)||(p.check?.base&&p.check.base!==D.head))?'stale':p.state
const badgeColor=s=>({merged:'purple',closed:'red',failed:'red',hold:'orange',stale:'orange',approved:'green',tested:'green',open:'green'}[s]||'')
const pill=(label,cls='')=>`<span class="pill ${esc(cls)}">${esc(label)}</span>`
function lines(text,diff=false){
 return `<div class="viewer" tabindex="0">${text.split('\n').map((line,i)=>{
  const kind=!diff?'':line.match(/^(@@|diff --git)/)?'hunk':line.startsWith('+')?'add':line.startsWith('-')?'del':''
  return `<div class="line ${kind}"><span class="ln">${i+1}</span><span>${esc(line)}</span></div>`
 }).join('')}</div>`
}
function fileView(f){
 const name=f.path, available=typeof f.text==='string'
 app.innerHTML=`<div class="fileView${name.endsWith('/SKILL.md')?' skillSource':''}"><aside><div class="flex"><h2>Files</h2><a href="#code" class="muted">${icon('git-branch')} main</a></div>
 <input id="fs" type="search" aria-label="Find a file" placeholder="Go to file"><div id="filelist"></div></aside>
 <section>${crumb(name)}<div class="box"><div class="boxTop"><b>${icon('code')} Code</b>
 <span>${Number(f.size).toLocaleString('en-US')} bytes</span><span class="spacer"></span>
 ${name.endsWith('/SKILL.md')?'<a href="#skills">Skills</a>':''}${copyBtn(name,'Copy path')}${available?`<button class="btn" id="getText">${icon('download')} Download text</button>`:''}</div>
 ${available?lines(f.text,/\.(diff|patch)$/.test(name)):'<p class="empty">This file is binary or too large for the local text preview.</p>'}</div></section></div>`
 if(available)$('getText').onclick=()=>{
  const leaf=name.split('/').at(-1).replace(/[\x00-\x1f\x7f\\\u202a-\u202e\u2066-\u2069]/g,'_')
  downloadText(leaf.endsWith('.txt')?leaf:leaf+'.txt',f.text)
 }
 const render=()=>{
  const q=$('fs').value.trim().toLowerCase()
  $('filelist').innerHTML=files.filter(r=>r.path.toLowerCase().includes(q)).map(r=>`<a class="itemLink ${f===r?'current':''}" href="#code/${encodeURIComponent(r.path)}">${icon('file')}<span>${esc(r.path)}</span></a>`).join('')||'<div class="empty">No files found</div>'
  const a=$('filelist').querySelector('.current')
  if(a)$('filelist').scrollTop=a.offsetTop-64
 }
 $('fs').oninput=render;render()
}
function browserTable(path){
 const prefix=path?path+'/':'', entries=new Map()
 for(const f of files){
  if(!f.path.startsWith(prefix))continue
  const suffix=f.path.slice(prefix.length), name=suffix.split('/')[0],folder=suffix.includes('/')
  const previous=entries.get(name)
  const c=commitMap.get(f.last)
  if(!previous||c&&(!previous.c||commits.indexOf(c)<commits.indexOf(previous.c)))entries.set(name,{name,folder,c})
 }
 const items=[...entries.values()].sort((a,b)=>b.folder-a.folder||a.name.localeCompare(b.name,'en'))
 const top=(path&&commits.find(c=>items.some(item=>item.c===c)))||commits[0]
 const parent=path.split('/').slice(0,-1).join('/')
 return `<div class="box tree">${top?`<div class="lastCommit boxTop">
 ${avatar(top.author,24)}<b>${esc(top.author)}</b><span class="clip subject">${commitTitle(top)}</span>
 <span class="spacer"></span><a class="commitHash" href="#commits/${routePart(top.id)}">${esc(short(top.id))}</a>${time(top.time)}
 <a class="commitLink" href="#commits">${icon('history')} <b>${commits.length}</b> <span>${commits.length===1?'Commit':'Commits'}</span></a></div>`:'<div class="boxTop">No commits yet</div>'}
 ${path?`<a class="entry" href="#code${parent?'/'+encodeURIComponent(parent):''}"><b>..</b></a>`:''}
 ${items.map(({name,folder,c})=>`<div class="entry">
 <a class="filename" href="#code/${encodeURIComponent(prefix+name)}">${icon(folder?'file-directory-fill':'file')}<span class="clip">${esc(name)}</span></a>
 <span class="clip subject">${c?commitTitle(c):''}</span>${c?time(c.time):''}</div>`).join('')||(path?'<div class="empty">Directory unavailable. <a href="#code">Back to main</a></div>':'<div class="empty">No files on main yet.</div>')}</div>`
}
function languages(){
 const langs={js:['JavaScript','#f1e05a'],cjs:['JavaScript','#f1e05a'],mjs:['JavaScript','#f1e05a'],py:['Python','#3572a5'],css:['CSS','#663399'],html:['HTML','#e34c26'],sh:['Shell','#89e051']}
 const data={}
 for(const f of files){
  const ext=f.path.split('.').at(-1)
  if(!Object.hasOwn(langs,ext))continue
  const [name,color]=langs[ext]
  if(!data[name])data[name]={name,color,bytes:0}
  data[name].bytes+=Number(f.size)||0
 }
 const vals=Object.values(data).sort((a,b)=>b.bytes-a.bytes),total=vals.reduce((a,b)=>a+b.bytes,0)
 if(!total)return ''
 return `<section><h2>Languages</h2>
 <div class="langBar">${vals.map(x=>`<i style="background:${x.color};flex:${x.bytes}"></i>`).join('')}</div>
 <div class="legend">${vals.map(x=>`<span><i style="background:${x.color}"></i><b>${x.name}</b> ${(100*x.bytes/total).toFixed(1)}%</span>`).join('')}</div>
 <small>By tracked source bytes.</small></section>`
}
function about(){
 const agents=[...new Set(prs.filter(p=>p.state==='merged').map(p=>p.agent))]
 return `<aside class="about"><section>
 <h2>About</h2><p>Review changes, inspect local checks and follow agent activity in one place.</p>
 <div class="topics"><a href="#swarm">Swarm</a><a href="#monitor">Insights</a><a href="#actions">Actions</a></div>
 <div class="asideLinks"><a href="#readme">${icon('book')} Overview</a><a href="#contributions">${icon('calendar')} Contributions</a><a href="#skills">${icon('book')} Skills ${smallNumber(library.length)}</a><a href="#pulls">${icon('git-merge')} <b>${prs.filter(p=>p.state==='merged').length}</b> merged pull requests</a>
 <a href="#queue">${icon('inbox')} <b>${prs.filter(p=>!['closed','merged'].includes(p.state)).length}</b> awaiting resolution</a></div></section>
 ${previewDays()}<section><h2><a href="#projects">Projects ${smallNumber(projects.length)}</a></h2>
 <div class="asideLinks">${projects.map(p=>`<a href="#monitor/${routePart(p.id)}">${icon('project')} ${esc(p.name)} <span class="spacer"></span>${icon('chevron-right')}</a>`).join('')}</div></section>
 <section><h2><a href="#pulls">Contributing agents ${smallNumber(agents.length)}</a></h2><div class="agentList">${agents.map(n=>`<a href="#pulls/${encodeURIComponent(n)}" aria-label="${esc(n)}" title="${esc(n)}">${avatar(n,32)}</a>`).join('')||'<small>No merged pull requests yet.</small>'}</div></section>
 ${languages()}</aside>`
}
function readme(){
 const docs=fileDocs([['README.md','README.md'],['docs/swarm.md','Swarm guide'],['docs/dispatch.md','Dispatch guide'],['docs/dispatch-example.json','Example plan']])
 return `<article class="box" id="readme"><div class="readmeBar"><b>${icon('book')} Overview</b><span class="spacer"></span>${fileMap.has('README.md')?link('README.md','View README'):''}</div>
 <div class="markdown"><h1>agent-status</h1><p>Browse a local snapshot of <code>main</code> and the review ledger. The browser is read-only.</p>
 <h2>Review a change</h2><p>Open <a href="#pulls">Pull requests</a> for proposals and diffs, or <a href="#actions">Actions</a> for check results and exit codes.</p>
 <h2>Follow the work</h2><p>Check <a href="#swarm">Swarm</a> for recorded runs, browse <a href="#skills">Skills</a> or pick a day in <a href="#contributions">Contributions</a> to inspect changes and prepare a weekly report.</p>
 ${docs.length?`<h2>Repository guides</h2><p>${docs.join(' · ')}</p>`:''}</div></article>`
}
function code(path=''){
 const f=fileMap.get(path)
 if(f)return fileView(f)
 const hold=prs.filter(p=>!['closed','merged'].includes(marked(p))).length
 const repo=`<div class="repoTitle flex">${avatar('agent-status',24)}<a class="repoName" href="#code">agent-status</a>${pill('Local')}<span class="spacer"></span>
 <div class="flex repoTools">${btn('#queue','inbox','Review queue '+hold)}${btn('#projects','project','Projects '+projects.length)}
 ${btn('#monitor','graph','Insights')}</div></div>`
 const branch=menu(icon('git-branch')+'<b>main</b>',`<b>Current branch</b><a href="#code">${icon('check')} main ${pill('Default')}</a><a href="#branches">View all branches</a><a href="#tags">View all tags</a>`)
 const green=menu(icon('code')+' Code',`<b>${icon('terminal')} Local repository</b>
 <p>Copy the current main commit to identify this snapshot.</p><div class="command"><code>${esc(D.head||'No commits yet')}</code>${D.head?copyBtn(D.head,'Copy commit SHA'):''}</div>
 ${fileDocs([['README.md','Readme'],['docs/swarm.md','Swarm guide']]).join('')}
 <a href="#commits">${icon('history')} Commit history</a>`,'greenMenu end')
 app.innerHTML=(path?'':repo)+`<div class="${path?'directory':'repoGrid'}" data-hero><section>
 <div class="toolbar flex">${branch}${path?crumb(path):`<a class="muted branchInfo" href="#branches">${icon('git-branch')} <b>${D.branches.length}</b> ${D.branches.length===1?'Branch':'Branches'}</a>
 <a class="muted branchInfo" href="#tags">${icon('tag')} <b>${D.tags.length}</b> ${D.tags.length===1?'Tag':'Tags'}</a>`}
 <span class="spacer"></span><button class="btn goFile" id="goFile" aria-label="Go to file">${icon('search')} Go to file <kbd>t</kbd></button>${green}</div>
 ${browserTable(path)}${path?'':readme()}</section>${path?'':about()}</div>`
 $('goFile').onclick=()=>find(true)
}

function refs(kind){
 const isBranch=kind==='branches'
 const list=isBranch?D.branches:D.tags
 app.innerHTML=head(isBranch?'Branches':'Tags',btn(isBranch?'#tags':'#branches',isBranch?'tag':'git-branch',isBranch?'Tags':'Branches'))+
  '<div class="box">'+(list.slice().sort((a,b)=>a.name==='main'?-1:b.name==='main'?1:a.name.localeCompare(b.name)).map(r=>{
   const p=isBranch&&prs.find(p=>p.branch===r.name)
   return `<div class="row">${icon(isBranch?'git-branch':'tag')} <div class="grow"><b>${esc(r.name)}</b> ${isBranch&&r.name==='main'?pill('Default'):''}<div class="muted"><code>${esc(r.id)}</code></div></div>
   ${p?`<a href="#pr/${routePart(p.id)}">#${esc(p.id)}</a>`:commitMap.has(r.id)?`<a href="#commits/${routePart(r.id)}">Commit</a>`:''}${copyBtn(r.id,'Copy commit SHA')}</div>`
  }).join('')||`<div class="empty">No ${isBranch?'branches':'tags'} yet.</div>`)+'</div>'
}
function projectsPage(){
 app.innerHTML=head('Projects',btn('monitor.html','graph','Standalone insights'))+`<section class="box">
 <div class="boxTop"><b>${icon('project')} ${count(projects.length,'project')}</b><span class="spacer"></span><span>Local snapshots</span></div>
 ${projects.map(p=>{
  const points=p.metrics.flatMap(m=>m.points).filter(t=>t.value!=null)
  const last=points.map(r=>r.at).sort().at(-1)
  return `<div class="row projectRow">${avatar(p.id,32)}<div class="grow"><h2><a href="#monitor/${routePart(p.id)}">${esc(p.name)}</a></h2><small>${count(p.metrics.length,'metric')} · ${count(points.length,'reading')}${last?' · Updated '+date(last):''}</small></div><div class="flex">
 ${btn('#swarm/'+routePart(p.id),'workflow','Swarm')}${btn('#skills/'+routePart(p.id),'book','Skills '+library.filter(s=>!s.ids.length||s.ids.includes(p.id)).length)}${btn('#monitor/'+routePart(p.id),'graph','Insights')}</div></div>`
 }).join('')||'<p class="empty">No projects are configured yet.</p>'}</section>`
}
function find(fileOnly=false){
 const dialog=$('finder')
 dialog.innerHTML=`<div class="flex">${icon('search')}<input id="findInput" type="search" aria-label="Search repository" autocomplete="off" placeholder="${fileOnly?'Find a file':'Search files, pull requests and projects'}">${ib('dismiss','x','Close search')}</div><div id="hits"></div>`
 const input=$('findInput')
 const results=[
  ...(!fileOnly?[...views.map(([k,g,t])=>['#'+k,g,t,k==='contributions'?'daily calendar activity weekly report':'']),
     ...library.map(s=>['#code/'+encodeURIComponent(s.file.path),'book',s.name+' · SKILL.md',s.summary]),...projects.map(p=>['#monitor/'+routePart(p.id),'project',p.name]),
     ...prs.slice().reverse().map(p=>['#pr/'+routePart(p.id),'git-pull-request','#'+p.id+' '+p.title,p.agent+' '+p.title])]:[]),
  ...files.map(f=>['#code/'+encodeURIComponent(f.path),'file',f.path])]
 const filter=()=>{
  const q=input.value.trim().toLowerCase()
  $('hits').innerHTML=results.filter(r=>(r[2]+' '+(r[3]||'')).toLowerCase().includes(q)).slice(0,100).map(([a,i,t])=>`<a href="${esc(a)}">${icon(i)} <span>${esc(t)}</span></a>`).join('')||'<p class="empty">No matching results</p>'
 }
 input.oninput=filter
 $('dismiss').onclick=()=>dialog.close()
 dialog.onkeydown=e=>{
  if(e.key==='Enter'&&e.target===input){$('hits').querySelector('a')?.click();e.preventDefault()}
  if(['ArrowDown','ArrowUp'].includes(e.key)){
   const next=e.key==='ArrowDown'?(e.target===input?$('hits').firstElementChild:e.target.nextElementSibling):(e.target.previousElementSibling||input)
   next?.focus();e.preventDefault()
  }
 }
 filter();dialog.showModal();input.focus()
}
function init(){
 shell(D)
 $('openSearch').onclick=()=>find()
 document.addEventListener('keydown',e=>{
  if(e.ctrlKey||e.metaKey||e.altKey||e.target.closest('input,select,textarea,dialog,[contenteditable]'))return
  if(e.key==='/'||e.key==='t'){e.preventDefault();find(e.key==='t')}
 })
 function render(){
  const [page,...args]=location.hash.slice(1).split('/')
  if(page==='app'){app.focus();return}
  const key=['pr','queue'].includes(page)?'pulls':tabs.some(t=>t[0]===page)?page:'code'
  selectTab(key)
  document.title=key==='code'?'agent-status':(tabs.find(t=>t[0]===key)?.[2]||'Code')+' · agent-status'
  const entering=app.dataset.view!==key
  app.dataset.view=key
  let path=''
  try{path=decodeURIComponent(args.join('/'))}catch{}
  Swarm.leave()
  if(Swarm.pages.includes(key)){Swarm.mount(key,args,entering);return}
  if(page==='monitor'){
   const project=projects.find(p=>p.id===args[0])||projects[0]
   if(!project?.metrics.length){
    app.innerHTML=head('Insights',btn('#projects','project','Projects'))+'<div class="box empty">No metrics configured for this project.</div>'
   }else Monitor.mount(app,projects,args,D.at)
   if(entering||args.length<2)window.scrollTo(0,0)
   return
  }
  if(page==='pr')pull(prs.find(p=>p.id===Number(args[0])),args[1],args[2])
  else if(page==='pulls'||page==='queue')pulls(page==='queue',path)
  else if(page==='projects')projectsPage()
  else if(page==='skills')skills(...path.split('/'))
  else if(page==='contributions')contributions(...path.split('/'))
  else if(page==='actions')actions()
  else if(page==='commits')commitList(path)
  else if(page==='tags'||page==='branches')refs(page)
  else code(path)
  if(page==='readme')$('readme')?.scrollIntoView()
  else if(page==='commits'&&commitMap.has(path))$('c-'+path)?.scrollIntoView({block:'center'})
  else window.scrollTo(0,0)
 }
 window.addEventListener('hashchange',render)
 render()
}
@@AGENT_STATUS_FILE@@ forge/discovery.js
// Only discover skill documents inside tracked skills directories.
const Discovery=(()=>{
 function catalog(files){
  return files.flatMap(file=>{
   const parts=file.path.split('/')
   const index=parts.lastIndexOf('skills',parts.length-3)
   if(parts.length<3||index<0||parts.at(-1)!=='SKILL.md')return []
   const depth=parts.length-index
   if(depth!==3&&depth!==4)return []
   const name=parts.at(-2)
   const ids=depth===4?[parts[index+1]]:[]
   const front=file.text?.match(/^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/)
   const summary=front?.[1].match(/^description:[ \t]*(.+)$/m)?.[1]?.trim().slice(0,240)||file.path
   return [{name,ids,summary,file}]
  }).sort((a,b)=>a.name.localeCompare(b.name,'en')||a.file.path.localeCompare(b.file.path,'en'))
 }
 // Match the fixed +08:00 civil time used by forge.portfolio, regardless of browser timezone.
 const localStamp=t=>new Date(Date.parse(t)+8*3600000).toISOString()
 const dayOf=t=>localStamp(t).slice(0,10)
 const shift=(k,n)=>new Date(Date.parse(k+'T00:00:00Z')+n*86400000).toISOString().slice(0,10)
 function calendar(commits,at){
  const end=dayOf(at),days=new Map()
  for(let i=-364;i<=0;i++)days.set(shift(end,i),[])
  for(const c of commits)days.get(dayOf(c.time))?.push(c)
  return days
 }
 return {catalog,calendar,localStamp,shift}
})()
if(typeof module!=='undefined' && module.exports)module.exports=Discovery
@@AGENT_STATUS_FILE@@ forge/library.js
const library=Discovery.catalog(files)
function skills(id,tab){
 const project=projects.find(p=>p.id===id),scope=project?.id||'all'
 const docs=library.filter(s=>!project||!s.ids.length||s.ids.includes(scope))
 const receipts=(D.swarm?.runs||[]).filter(r=>!project||r.project===scope)
  .flatMap(r=>r.agents.filter(a=>a.skill).map(a=>({name:a.skill,role:a.title||a.id,project:r.project,run:r.id})))
 const log=tab==='assignments'
 const route='#skills/'+routePart(scope)
 const switcher=`<select id="skillProject" aria-label="Filter skills by project">
  <option value="all">All projects</option>${projects.map(p=>`<option value="${esc(p.id)}" ${p===project?'selected':''}>${esc(p.name)}</option>`).join('')}</select>`
 app.innerHTML=head('Skills',switcher)+`<div class="repoGrid" data-hero><section>
  <div class="skillTools">
   <div class="flex"><a href="${route}" ${log?'':'aria-current="page"'}>${icon('book')} Library ${smallNumber(docs.length)}</a>
    <a href="${route}/assignments" ${log?'aria-current="page"':''}>${icon('history')} Assignments ${smallNumber(receipts.length)}</a></div>
   <input id="skillQuery" type="search" aria-label="Find a skill" placeholder="Find a skill…">
  </div>
  <div class="box"><div class="boxTop"><b id="skillTotal" aria-live="polite"></b><span class="spacer"></span>
   ${log?'<a href="#swarm">View runs</a>':'<a href="#code">Browse files</a>'}</div><div id="skillRows"></div></div>
 </section><aside class="about">
  <section><h2>${log?'Recorded assignments':'About this library'}</h2>
  <div class="muted">${log?'Assignments show the skill name recorded for each job at export time. A name alone does not establish which revision ran.':'Select a skill to read its tracked SKILL.md. Shared skills appear in every project. Put project guides in skills/&lt;project&gt;/&lt;name&gt;/SKILL.md.'}</div></section>
  <section><h2>Related resources</h2><div class="asideLinks">
   <a href="${project?'#monitor/'+routePart(scope):'#projects'}">${icon('graph')} ${project?'Project insights':'Projects'}</a>
   <a href="#contributions">${icon('calendar')} Daily contributions</a>
   ${fileDocs([['docs/dispatch.md','Dispatch guide'],['docs/dispatch-example.json','Example plan'],['docs/swarm.md','Swarm guide'],['README.md','Readme']]).join('')}</div></section>
 </aside></div>`
 $('skillProject').onchange=e=>{location.hash='skills/'+routePart(e.target.value)+(log?'/assignments':'')}
 function filter(){
  const q=$('skillQuery').value.trim().toLowerCase()
  const rows=(log?receipts:docs).filter(s=>[s.name,s.summary,s.role,s.run,s.project].join(' ').toLowerCase().includes(q))
  $('skillTotal').textContent=count(rows.length,log?'assignment':'skill')
  $('skillRows').innerHTML=rows.map(s=>log?
   `<a class="row" data-assignment="${esc(s.name)}" href="#swarm/${routePart(s.project)}/${routePart(s.run)}">${icon('history')}<div class="grow"><b>${esc(s.name)}</b>
    <div class="muted">${esc(s.project)} · ${esc(s.run)} · ${esc(s.role)}</div></div> Run ${icon('chevron-right')}</a>`:
   `<a class="row skillDoc" data-skill="${esc(s.name)}" href="#code/${encodeURIComponent(s.file.path)}">
    ${icon('book')}<div class="grow"><b>${esc(s.name)}</b><p>${esc(s.summary)}</p>
    <div class="flex">${s.ids.length?s.ids.map(id=>pill(projects.find(p=>p.id===id)?.name||id)).join(''):pill('Shared')}</div></div>
    <code>${esc(short(s.file.sha))}</code>${icon('chevron-right')}</a>`).join('')||
   `<div class="empty">${icon('book',24)}<h2>${q?'No matching skills':log?'No recorded assignments for this project':'No skills mapped to this project'}</h2>
    ${q?'<button class="blue" id="clearQuery">Clear search</button>':library.length?'<a href="#skills">Browse all skills</a>':'Track a guide at <code>skills/&lt;name&gt;/SKILL.md</code> and refresh the snapshot.'}</div>`
  if($('clearQuery'))$('clearQuery').onclick=()=>{$('skillQuery').value='';filter();$('skillQuery').focus()}
 }
 $('skillQuery').oninput=filter;filter()
}
@@AGENT_STATUS_FILE@@ forge/contributions.js
const daily=Discovery.calendar(commits,D.at)
const dates=[...daily.keys()]
const recent=dates.findLast(d=>daily.get(d).length)||dates.at(-1)
const level=n=>n>=10?4:n>=5?3:n>=2?2:n?1:0
const labelDay=k=>count(daily.get(k).length,'contribution')+' on '+date(k)
function previewDays(){
 const span=dates.slice(-91),total=span.reduce((n,k)=>n+daily.get(k).length,0)
 return `<section><h2><a href="#contributions">Daily contributions</a></h2>
 <a class="previewDays" href="#contributions" aria-label="View daily contributions">
  ${span.map(d=>`<i title="${labelDay(d)}" data-density="${level(daily.get(d).length)}"></i>`).join('')}
 </a><small>${count(total,'change')} on main in 13 weeks</small></section>`
}
function weeklyPanel(){
 if(!projects.length)return '<p class="empty">Add a project to enable weekly reports.</p>'
 return `<div class="mon calendarReport">
  <div class="reportDetails">
   <div class="flex"><div class="segments">
    <button id="weekBack" aria-label="Previous week" title="Previous week">${icon('chevron-left')}</button>
    <button id="weekAhead" aria-label="Next week" title="Next week">${icon('chevron-right')}</button></div>
    <b id="reportRange"></b></div>
   <small id="reportCoverage" role="status"></small>
  </div>
  <div class="reportActions">
   <select id="weekProject" aria-label="Weekly report project">${projects.map(p=>`<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('')}</select>
   <button class="accent" id="weekReport" aria-haspopup="dialog" aria-describedby="reportRange reportCoverage">${icon('file')} Weekly report</button>
  </div>
  ${Monitor.reportDialog()}
 </div>`
}
function contributions(selected,projectId='agent-status'){
 if(!daily.has(selected))selected=recent
 const first=dates[0],last=dates.at(-1)
 // One column per Taipei reporting week, Monday first.
 const offset=(new Date(first).getUTCDay()+6)%7
 let project=projects.find(p=>p.id===projectId)||projects.find(p=>p.id==='agent-status')||projects[0]
 const total=dates.reduce((sum,k)=>sum+daily.get(k).length,0)
 const labels=dates.map((k,i)=>{
  if((i===0?+k.slice(-2)>15:k.slice(-2)!=='01')||i>dates.length-15)return ''
  const col=1+Math.floor((i+offset)/7)
  return `<span style="grid-column:${col};grid-row:1">${date(k).slice(0,3)}</span>`
 }).join('')
 const cells=dates.map((k,i)=>{
  const n=daily.get(k).length,t=labelDay(k)
  return `<button data-contribution-day="${k}" data-count="${n}" data-density="${level(n)}"
    style="grid-column:${1+Math.floor((i+offset)/7)};grid-row:${2+(i+offset)%7}"
    aria-label="${t}" title="${t}" tabindex="${selected===k?0:-1}" aria-pressed="${selected===k}"></button>`
 }).join('')
 app.innerHTML=head('Contributions',btn('#commits','history','Commits'))+`<div class="repoGrid" data-hero>
 <section><div class="box dailyPanel">
  <div class="flex"><h2>${count(total,'contribution')} in the last year</h2><span class="spacer"></span>
   <small>${date(first)} – ${date(last)}</small></div>
  <div class="dailyMap"><div class="daysOfWeek"><span>Mon</span><span>Wed</span><span>Fri</span></div>
   <div class="daysScroll"><div class="dayGrid" role="group" aria-label="Daily contributions, Taipei time">${labels}${cells}</div></div></div>
  <div class="flex"><small id="focusDay">${labelDay(selected)}</small><span class="spacer"></span>
   <small class="dayScale">Less ${[0,1,2,3,4].map(n=>`<i data-density="${n}"></i>`).join('')} More</small></div>
  ${weeklyPanel()}
 </div>
 <div class="dailyHead flex"><h2 id="dailyDate"></h2><span class="spacer"></span>
  ${ib('dayBack','chevron-left','Previous day')}<input id="pickDay" type="date" min="${first}" max="${last}" aria-label="Choose contribution day">${ib('dayAhead','chevron-right','Next day')}
 </div>
 <div class="box" id="dailyList" aria-live="polite"></div></section>
 <aside class="about"><section><h2>Repository activity</h2>
  <div class="muted">Each direct commit or pull request merge on main counts once, by date in Taipei. Branch commits and test measurements are excluded.</div>
  <div class="asideLinks">${total?`<a id="lastActive" href="#contributions/${recent}">${icon('calendar')} Last active day · ${date(recent)}</a>`:''}
   <a href="#pulls">${icon('git-pull-request')} Pull requests</a></div></section>
 <section><h2>Project measurements</h2>
  <div class="muted">Reports cover Monday to Sunday in Taipei. Open Insights to choose specific metrics for this week.</div>
  <div class="asideLinks">${projects.map(p=>`<a data-insights="${esc(p.id)}" href="#monitor/${routePart(p.id)}">${icon('graph')} ${esc(p.name)}</a>`).join('')}</div>
 </section></aside></div>`
 const grid=app.querySelector('.dayGrid'),scroll=grid.parentElement
 const buttons=Array.from(grid.querySelectorAll('button'))
 const calendarLink=k=>'#contributions/'+k+(project?'/'+routePart(project.id):'')
 function remember(){
  // Preserve the date and project without creating history entries for every arrow key.
  try{history.replaceState(null,'',calendarLink(selected))}catch{}
 }
 function shiftWeek(n){
  const k=Discovery.shift(selected,n*7)
  show(k<first?first:k>last?last:k)
 }
 const links=app.querySelectorAll('[data-insights]')
 let activeWeek
 function updateWeek(){
  if(!project)return
  const {start,end}=Weekly.period(selected)
  for(const a of links)a.href='#monitor/'+routePart(a.dataset.insights)+'/'+selected
  if(activeWeek===start+'/'+project.id)return
  activeWeek=start+'/'+project.id
  for(const b of buttons){
   const day=b.dataset.contributionDay
   b.toggleAttribute('data-report-week',day>=start&&day<=end)
  }
  const {valid,total,metrics}=Weekly.coverage(project,start)
  $('weekReport').disabled=!project.metrics.length
  $('reportRange').textContent=Monitor.range(start,end)
  $('reportCoverage').textContent=total?
    count(metrics,'metric')+' · '+count(valid,'valid measurement')+(total>valid?' · '+(total-valid)+' missing':''):
    'No measurements this week'
  $('weekBack').disabled=start<=first
  $('weekAhead').disabled=end>=last
  if($('lastActive'))$('lastActive').href=calendarLink(recent)
 }
 if(project){
  $('weekBack').onclick=()=>shiftWeek(-1)
  $('weekAhead').onclick=()=>shiftWeek(1)
  $('weekProject').value=project.id
  $('weekProject').onchange=e=>{
   project=projects.find(p=>p.id===e.target.value)
   const jump=$('dailyList').querySelector('a[href^="#contributions/"]')
   if(jump)jump.href=calendarLink(recent)
   updateWeek()
   remember()
  }
  $('weekReport').onclick=()=>Monitor.preview(app,project,project.metrics.map(m=>m.id),selected)
 }
 function show(k,focus=false){
  if(!daily.has(k))return
  const changed=selected!==k
  selected=k
  if(changed)remember()
  updateWeek()
  const rows=daily.get(k)
  const target=buttons[dates.indexOf(k)]
  for(const b of buttons){
   b.tabIndex=b===target?0:-1
   b.setAttribute('aria-pressed',String(b===target))
  }
  $('dailyDate').textContent=date(k)
  $('pickDay').value=k
  $('dayBack').disabled=k===first
  $('dayAhead').disabled=k===last
  $('focusDay').textContent=labelDay(k)
  const merged=rows.filter(c=>prs.some(p=>p.merge===c.id)).length
  $('dailyList').innerHTML=`<div class="boxTop"><b>${count(rows.length,'contribution')}</b><span class="spacer"></span>
   <small>${count(rows.length-merged,'direct commit')} · ${merged} merged PR${merged===1?'':'s'}</small></div>`+
   (rows.map(c=>{
    const pr=prs.find(p=>p.merge===c.id)
    return `<div class="row">${icon(pr?'git-merge':'git-commit')}<div class="grow"><b>${commitTitle(c)}</b>
      <div class="muted">${esc(pr?pr.agent:c.author)} · ${pr?'Merged PR':'Direct commit'} · ${Discovery.localStamp(c.time).slice(11,16)} Taipei</div></div>
      <a href="#commits/${routePart(c.id)}"><code>${esc(short(c.id))}</code></a></div>`
   }).join('')||`<div class="empty">No changes on main that day.${total?`<br><a href="${calendarLink(recent)}">View last active day</a>`:''}</div>`)
  if(focus)target.focus({preventScroll:true})
  const a=target.getBoundingClientRect(),b=scroll.getBoundingClientRect()
  if(a.left<b.left+2||a.right>b.right-2)scroll.scrollLeft+=a.left-b.left-b.width/2
 }
 for(const b of buttons){
  const k=b.dataset.contributionDay
  b.onmouseenter=b.onfocus=()=>{$('focusDay').textContent=b.title}
  b.onmouseleave=b.onblur=()=>{$('focusDay').textContent=labelDay(selected)}
  b.onclick=()=>show(k)
  b.onkeydown=e=>{
   const steps={ArrowRight:7,ArrowLeft:-7,ArrowUp:-1,ArrowDown:1}
   if(!Object.hasOwn(steps,e.key))return
   e.preventDefault()
   show(Discovery.shift(k,steps[e.key]),true)
  }
 }
 $('pickDay').onchange=e=>show(daily.has(e.target.value)?e.target.value:selected)
 $('dayBack').onclick=()=>show(Discovery.shift(selected,-1))
 $('dayAhead').onclick=()=>show(Discovery.shift(selected,1))
 show(selected)
}
@@AGENT_STATUS_FILE@@ forge/reviews.js
const labels={merged:'Merged',closed:'Closed',tested:'Checked',checking:'Checking',approved:'Approved',hold:'On hold',failed:'Failed',stale:'Recheck required',open:'Open',refresh:'Updated',check:'Checked',approve:'Approved',merging:'Merging'}
const patchButton=p=>p.cut?'<span class="muted">Partial diff. Full patch unavailable in this snapshot.</span>':p.diff?`<button class="btn patch">${icon('download')} Download patch</button>`:''
const reviewURL=p=>'#pr/'+routePart(p.id)
const checkURL=(p,e)=>reviewURL(p)+'/checks/event-'+p.events.indexOf(e)
const prIcon=p=>icon(p.state==='merged'?'git-merge':p.state==='closed'?'git-pull-request-closed':'git-pull-request')
const status=p=>pill(labels[marked(p)]||marked(p),badgeColor(marked(p)))
const delta=p=>`<span class="delta"><b class="success">+${p.stats.reduce((n,a)=>n+Number(a[0]),0)}</b> <b class="danger">−${p.stats.reduce((n,a)=>n+Number(a[1]),0)}</b></span>`
let mode='all', query='',lastFilter=''
function pulls(queue,agent){
 const key=(queue?'queue:':'pulls:')+agent
 if(key!==lastFilter){mode=queue?'review':'all';query=agent;lastFilter=key}
 const filters={all:['All',()=>true],open:['Open',p=>!['merged','hold','failed','closed'].includes(marked(p))],merged:['Merged',p=>p.state==='merged'],hold:['Held',p=>['hold','failed'].includes(marked(p))],closed:['Closed',p=>p.state==='closed']}
 if(queue)filters.review=['Review queue',p=>!['closed','merged'].includes(marked(p))]
 app.innerHTML=`<div class="pullSearch flex"><label for="search">${icon('filter')} Filters</label><input type="search" id="search" placeholder="Search by title, agent, file, SHA or #number">
 ${btn('#actions','play','Checks')}${btn('#commits','history','Commits')}</div>
 <div class="box"><div class="boxTop filters" id="filter"></div><div id="rows"></div></div>`
 function paint(){
  $('filter').innerHTML=Object.entries(filters).map(([k,[label,fn]])=>`<button data-type="${k}" aria-pressed="${mode===k}">${icon(({all:'git-pull-request',merged:'git-merge',open:'issue-opened',hold:'stop',closed:'check',review:'inbox'})[k])} ${prs.filter(fn).length} ${label}</button>`).join('')
  $('rows').innerHTML=prs.filter(filters[mode][1]).filter(p=>[p.title,p.author,p.agent,'#'+p.id,p.branch,p.head,p.merge,...p.stats.map(t=>t[2])].join(' ').toLowerCase().includes(query.trim().toLowerCase())).reverse().map(p=>`<a class="row prRow" href="${reviewURL(p)}">
  <span class="prIcon ${badgeColor(marked(p))}">${prIcon(p)}</span><div class="grow"><div class="title">${esc(p.title)} ${status(p)}</div>
  <small>#${esc(p.id)} by ${esc(p.agent)} · ${time(p.events.at(-1)?.at)} · ${count(p.stats.length,'file')} ${p.approval?' · Reviewed by '+esc(p.approval.by):''}</small></div>
  <span class="asideDelta">${delta(p)} <code>${esc(short(p.merge||p.head))}</code></span>${avatar(p.agent,24)}</a>`).join('')||(prs.length?'<div class="empty">No matching pull requests.</div>':'<div class="empty">No pull requests yet. Submit a change locally to start a review.</div>')
 }
 $('filter').onclick=e=>{const b=e.target.closest('[data-type]');if(b){mode=b.dataset.type;paint()}}
 $('search').value=query
 $('search').oninput=e=>{query=e.target.value;paint()}
 paint()
}
function trace(p){
 const c=p.check
 return `<aside class="about trace"><section><h3>Reviewers</h3>${p.approval?`<div class="flex">${avatar(p.approval.by)}<b>${esc(p.approval.by)}</b> ${icon('check')}</div>`:'No approval recorded'}</section>
 <section><h3>Agent</h3><div class="flex">${avatar(p.agent)} ${esc(p.agent)}</div>${p.author?`<small>Git author · ${esc(p.author)}</small>`:''}</section>
 <section><h3>Revision history</h3>${[['Fork point',p.fork],['Head',p.head],['Base',c?.base],['Checked tree',c?.tree],['Merge commit',p.merge]].filter(a=>a[1]).map(([n,v])=>`<div class="flex">${n}<span class="spacer"></span><code title="${esc(v)}">${esc(short(v))}</code>${copyBtn(v)}</div>`).join('')}</section>
 <section>${patchButton(p)}</section></aside>`
}
function conversation(p){
 const evidence=p.events.filter(e=>!['checking','merging'].includes(e.kind))
 return evidence.map(e=>{
  const who=e.by||p.agent
  if(e.note)return `<div class="conversation">${avatar(who,40)}
  <article class="box"><div class="boxTop"><b>${esc(who)}</b> ${({open:'opened this pull request',hold:'put this on hold',approve:'approved these changes'})[e.kind]||esc(e.kind)} ${time(e.at)}</div>
  <div class="note">${esc(e.note)}</div></article></div>`
  const check=e.kind==='check'
  const revision=e.merge||e.head
  const href=check?checkURL(p,e):commitMap.has(revision)?'#commits/'+routePart(revision):''
  const text=check?(e.ok?'Checks passed':'Checks failed'):(labels[e.kind]||e.kind)
  const content=`${esc(text)} <code>${esc(short(check?e.trial:revision))}</code>`
  return `<div class="timeline">${icon(check?(e.ok?'check-circle':'x-circle'):e.kind==='merged'?'git-merge':'git-commit')} ${href?`<a href="${href}">${content}</a>`:content} · ${time(e.at)}</div>`
 }).join('')||'<p class="empty">No review activity yet.</p>'
}
function checkView(p,trial){
 const c=trial?p.events.find((e,i)=>e.kind==='check'&&('event-'+i===trial||e.trial===trial)):p.check
 const q=c?.proof
 if(!c)return '<p class="empty">No check recorded.</p>'
 return `<section class="box receipt"><div class="boxTop"><b>${icon(c.ok?'check-circle':'x-circle')} Local check · ${c.ok?'Passed':'Failed'}</b> ${pill('Exit '+c.code,c.ok?'green':'red')}</div>
 <div class="note">${q?.session?`${esc(q.session)} · ${esc(q.pane)} · ${q.cleanup&&q.server_gone?'Session closed':'Cleanup unconfirmed'}`:'Local command'}<p>Test commit <code>${esc(c.trial||'Unavailable')}</code></p>
 <pre class="output">${esc(q?.stdout||c.log||'No console output.')}</pre>
 <details><summary>Command and original receipt</summary><pre class="output">${esc(JSON.stringify(c,null,2))}</pre></details></div></section>`
}
function pull(p,tab='conversation',trial){
 if(!p)return pulls(false,'')
 const root=reviewURL(p)
 const filesTab=tab==='files'
 const bar=[['conversation','comment-discussion','Conversation'],['checks','check-circle','Checks'],['files','file-diff','Files changed',p.stats.length]]
 app.innerHTML=`<div class="prTitle"><h1>${esc(p.title)} <span class="muted">#${esc(p.id)}</span></h1>
 <div class="flex">${status(p)} <span><b>${esc(p.agent)}</b> ${p.state==='merged'?'merged changes into':'proposed changes to'} <code class="ref">main</code> from <code class="ref">${esc(p.branch)}</code> · ${time(p.events[0]?.at)}</span></div></div>
 <nav class="prTabs">${bar.map(([k,g,t,n])=>`<a href="${root}${k==='conversation'?'':'/'+k}" ${k===tab?'aria-current="page"':''}>${icon(g)}${t}${smallNumber(n)}</a>`).join('')}<span class="spacer"></span>${delta(p)}</nav>
 ${filesTab?`<div class="box"><div class="boxTop fileTools"><select aria-label="Changed files" id="choose">${p.stats.map(([a,d,f],i)=>`<option value="${i}">${esc(f)} +${esc(a)} −${esc(d)}</option>`).join('')}</select>
 ${patchButton(p)}</div><div id="change"></div></div>`:`<div class="repoGrid"><div>${tab==='checks'?checkView(p,trial):conversation(p)}</div>${trace(p)}</div>`}`
 const patch=app.querySelector('.patch')
 if(patch)patch.onclick=()=>downloadText('PR-'+Number(p.id)+'.patch',p.diff)
 if(!filesTab)return
 const pick=$('choose')
 if(!p.stats.length){
  pick.disabled=true
  $('change').innerHTML='<div class="empty">No changed files in this revision.</div>'
  return
 }
 // The export generates numstat and patch in the same order, with renames disabled.
 // Use the index so quoted paths, non-ASCII names and spaces also work.
 const parts=(p.diff||'').split(/(?=^diff --git )/m).filter(part=>part.startsWith('diff --git '))
 function show(){
  const i=pick.selectedIndex
  const name=p.stats[i][2],part=parts[i]
  $('change').innerHTML=`<div class="boxTop"><b class="codehead">${esc(name)}</b> ${fileMap.has(name)?link(name,'View on main'):''}</div>`+
   (part?lines(part,true):'<div class="note">Diff unavailable in this snapshot.</div>')
 }
 pick.onchange=show;show()
}
function commitList(current){
 app.innerHTML=head('Commits',btn('#code','git-branch','main'))+'<div class="box">'+(commits.map(c=>{
  const p=prs.find(p=>p.merge===c.id)
  return `<div class="row noavatar ${c.id===current?'selected':''}" id="c-${esc(c.id)}">${avatar(c.author,28)}<div class="grow"><b>${commitTitle(c)}</b>
  <div class="muted">${esc(c.author)} · ${date(c.time)} · ${p?'Merged':'Direct commit'}</div></div>
  <code>${esc(short(c.id))}</code>${copyBtn(c.id)}</div>`
 }).join('')||'<div class="empty">No commits on main yet.</div>')+'</div>'
}
function actions(){
 const runs=prs.flatMap(p=>p.events.filter(e=>e.kind==='check').map(e=>({e,p}))).sort((a,b)=>b.e.at.localeCompare(a.e.at))
 app.innerHTML=head('Actions',btn('#monitor/agent-status','graph','Check metrics'))+`<div class="box"><div class="boxTop"><b>${count(runs.length,'workflow run')}</b></div>
 ${runs.map(({e,p})=>`<a href="${checkURL(p,e)}" class="row">
 <span class="${e.ok?'success':'danger'}">${icon(e.ok?'check-circle-fill':'x-circle',18)}</span><div class="grow"><b>${esc(p.title)}</b><div class="muted">Local check · #${esc(p.id)} · ${esc(p.agent)} · Exit ${esc(e.code)} · <code>${esc(short(e.trial))}</code></div></div>${time(e.at)}</a>`).join('')||'<div class="empty">No checks yet. <a href="#pulls">Browse pull requests</a> to see proposals.</div>'}</div>`
}
init()
@@AGENT_STATUS_FILE@@ forge/monitor-shell.js
shell(M,true)
document.title='Insights · agent-status'
selectTab('monitor')
function redraw(){
 $('app').dataset.view='monitor'
 Monitor.mount($('app'),M.projects,location.hash.slice(1).split('/').slice(1),M.at)
}
window.addEventListener('hashchange',redraw)
redraw()
@@AGENT_STATUS_FILE@@ forge/monitor.js
// Read-only view. Changing the selection never dispatches an agent or writes a ledger.
;(() => {
 'use strict'
 const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
 const fmt=n=>n==null?'—':n!==0 && Math.abs(n)<.001?n.toPrecision(3):n.toLocaleString('en-US',{maximumFractionDigits:3})
 const day=(date,offset=0)=>new Date(Date.parse(date+'T00:00:00Z')+offset*86400000).toISOString().slice(0,10)
 const months='Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ')
 const month=d=>months[Number(d.slice(5,7))-1]
 const short=d=>month(d)+' '+Number(d.slice(8,10))
 const full=d=>short(d)+', '+d.slice(0,4)
 const range=(a,b)=>a.slice(0,4)!==b.slice(0,4)?full(a)+' – '+full(b):
  short(a)+' – '+(month(a)===month(b)?Number(b.slice(8,10))+', '+b.slice(0,4):full(b))
 const unitFor=(value,unit)=>esc(Math.abs(value)===1 && ['pts','runs','tokens','PRs','percentage points'].includes(unit)?unit.slice(0,-1):unit)
 const reading=(value,unit)=>fmt(value)+' '+unitFor(value,unit)
 const count=(n,noun)=>fmt(n)+' '+noun+(n===1?'':'s')
 const latest=(p,fallback)=>p.metrics.reduce((last,m)=>{
  const d=m.points.at(-1)?.at.slice(0,10)
  return d && (!last||d>last)?d:last
 },'')||fallback
 const icons={
  left:'M15 6l-6 6 6 6',right:'M9 6l6 6-6 6',
  report:'M14 3H5v18h14V8l-5-5v5h5M9 16h6M9 12h6',
  chart:'M4 4v16h16M7 14l4-5 4 3 5-7',
  calendar:'M4 5h16v16H4zM4 10h16M8 3v4m8-4v4',
  down:'M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4',
  close:'M6 6l12 12M18 6 6 18'
 }
 const icon=k=>`<svg aria-hidden="true" class="ic" viewBox="0 0 24 24"><path d="${icons[k]}"/></svg>`
 const save=(name,data,mime)=>{
  const link=document.createElement('a')
  const url=URL.createObjectURL(data instanceof Blob?data:new Blob([data],{type:mime+';charset=utf-8'}))
  link.href=url;link.download=name;document.body.append(link);link.click();link.remove()
  setTimeout(()=>URL.revokeObjectURL(url),30000)
 }
 async function png(svg){
  const img=new Image(),url=URL.createObjectURL(new Blob([svg],{type:'image/svg+xml;charset=utf-8'}))
  try{
   img.src=url;await img.decode()
   const c=document.createElement('canvas')
   const scale=Math.min(2,14000/img.naturalWidth)
   c.width=img.naturalWidth*scale;c.height=img.naturalHeight*scale
   c.getContext('2d').drawImage(img,0,0,c.width,c.height)
   return await new Promise((resolve,reject)=>c.toBlob(blob=>blob?resolve(blob):reject(Error('PNG')),'image/png'))
  } finally {URL.revokeObjectURL(url)}
 }
 function spark(points){
  const real=points.filter(p=>p.value!=null).map(p=>p.value)
  if(!real.length)return ''
  const lo=real.reduce((a,b)=>Math.min(a,b)),hi=real.reduce((a,b)=>Math.max(a,b))
  const x=i=>points.length===1?30:3+i*54/(points.length-1)
  const y=v=>hi===lo?14:23-18*(v-lo)/(hi-lo)
  const path=points.map((p,i)=>p.value===null?'':`${points[i-1]?.value!=null?'L':'M'}${x(i)},${y(p.value)}`).join('')
  const dots=points.map((p,i)=>p.value==null?'':`<circle cx="${x(i)}" cy="${y(p.value)}" r="1.75" fill="currentColor"/>`).join('')
  return `<svg class="spark" viewBox="0 0 60 28" aria-hidden="true"><path d="${path}" fill="none" stroke="currentColor" stroke-width="1.7"/>${dots}</svg>`
 }
 function calendar(project,end,start){
  const counts=new Map()
  for(const m of project.metrics)for(const p of m.points){
   const k=p.at.slice(0,10)
   if(p.value!=null)counts.set(k,(counts.get(k)||0)+1)
  }
  const last=[...counts.keys()].sort().at(-1)
  const anchor=last && last>end && day(end,351)>=last?Weekly.period(last).end:end
  const first=day(anchor,-363)
  const cells=Array.from({length:364},(_,i)=>day(first,i))
  const n=cells.reduce((sum,k)=>sum+(counts.get(k)||0),0)
  let html='<span class="weekday"></span>',previous=''
  for(let w=0;w<52;w++){
   const label=month(cells[7*w])
   // Keep abbreviated month names clear of the next label and the right edge.
   const visible=label!==previous && w<51 && (w>0 || label===month(cells[14]))
   html+=`<span>${visible?label:''}</span>`
   previous=label
  }
  for(let i=0;i<7;i++){
   html+=`<span class="weekday">${['Mon','','Wed','','Fri','','Sun'][i]}</span>`
   for(let w=0;w<52;w++){
    const k=cells[w*7+i],value=counts.get(k)||0,label=count(value,'measurement')+' on '+full(k)
    html+=`<button title="${label}" aria-label="${label}" tabindex="${value||k===start?0:-1}" aria-pressed="${k>=start&&k<=end}" class="${k>=start&&k<=end?'is-week':''}" data-day="${k}" data-level="${value>10?4:value>5?3:value>2?2:value>0?1:0}"></button>`
   }
  }
  return `<section class="panel heat"><div class="meta-row"><h2>${count(n,'measurement')} in the last 52 weeks</h2>
   <small>${range(first,anchor)}</small></div>
   <div class="year-map"><div class="matrix">${html}</div></div>
   <div class="meta-row"><small class="hover">Select a day to view its week. Missing values are excluded.</small>
   <div class="leg">Less ${[0,1,2,3,4].map(n=>`<i class="chip" data-level="${n}"></i>`).join('')} More</div></div></section>`
 }
 // Both the contribution calendar and Insights use this sandboxed preview.
 function reportDialog(){
  return `
   <dialog aria-labelledby="report-title"><div class="rowtools reportbar"><h2 id="report-title">Weekly report preview</h2><div class="actions">
    <button id="md" aria-label="Download Markdown">Markdown</button><button class="accent" id="html" aria-label="Download HTML">${icon('down')} HTML</button><button id="closeReport" aria-label="Close preview">${icon('close')}</button></div></div>
    <iframe sandbox="" title="Weekly report"></iframe></dialog>`
 }
 function preview(root,project,ids,day,type='line'){
  const {start}=Weekly.period(day)
  const file=`${project.id}-${start}-weekly`
  const dialog=root.querySelector('dialog')
  const html=Weekly.report(project,ids,start,type)
  dialog.querySelector('iframe').srcdoc=html
  dialog.querySelector('#html').onclick=()=>save(file+'.html',html,'text/html')
  dialog.querySelector('#md').onclick=()=>save(file+'.md',Weekly.markdown(project,ids,start),'text/markdown')
  dialog.querySelector('#closeReport').onclick=()=>dialog.close()
  dialog.onclick=e=>{
   if(e.target!==dialog)return
   const rect=dialog.getBoundingClientRect()
   if(e.clientX<rect.left||e.clientX>rect.right||e.clientY<rect.top||e.clientY>rect.bottom)dialog.close()
  }
  dialog.showModal()
  dialog.scrollTop=0
 }
 function mount(root,projects,route,at){
  const byId=(arr,id)=>arr.find(p=>p.id===id)
  if(!projects.length){root.textContent='No projects have been imported.';return}
  const source=byId(projects,route[0])||projects[0]
  const project=Weekly.english?.(source)??source
  const metric=byId(project.metrics,route[2])||project.metrics[0]
  const type=route[3]==='bar'?'bar':'line'
  const newest=latest(project,at.slice(0,10))
  let period,anchor=route[1]
  try {period=Weekly.period(anchor)}catch{period=Weekly.period(newest);anchor=period.start}
  const {start,end}=period
  const last=at.slice(0,10),first=day(last,-364)
  const backDay=anchor<first?first:anchor>last?last:anchor
  const inCalendar=start<=last&&end>=first
  const backLink='index.html#contributions'+(inCalendar?'/'+backDay+'/'+project.id:'')
  const selected=new Set(route[4]===undefined?project.metrics.map(m=>m.id):route[4].split(',').filter(id=>byId(project.metrics,id)))
  const stats=m=>Weekly.stats(m,start)
  const data=stats(metric),delta=data.delta
  const outcome=delta==null||delta===0||metric.better==='neutral'?'':(delta>0)===(metric.better==='higher')?'up':'down'
  const value=(n,unit=metric.unit)=>fmt(n)+(n==null||!unit?'':'<small>'+unitFor(n,unit)+'</small>')
  const lastValid=metric.points.filter(p=>p.value!=null).at(-1)?.at.slice(0,10)
  const changeUnit=metric.unit==='%'?'percentage points':metric.unit
  const file=`${project.id}-${start}`
  const reportIds=()=>project.metrics.map(m=>m.id).filter(id=>selected.has(id))
  const hash=(d=anchor,id=metric.id,kind=type)=>`#monitor/${project.id}/${d}/${id}/${kind}/${reportIds().join(',')}`
  const rows=project.metrics.map(m=>{
   const s=stats(m),active=m.id===metric.id
   return `<div class="choice ${active?'active':''}">
    <button class="choose" data-metric="${m.id}" aria-pressed="${active}"><span><strong>${esc(m.name)}</strong>
     <small>${s.points.length?(s.latest==null?'Missing':reading(s.latest,m.unit))+' · '+s.valid.length+'/'+s.points.length+' valid':'No data'}</small></span>${spark(s.points)}</button>
    <label class="checkcol" title="Include in weekly report"><input type="checkbox" aria-label="Include ${esc(m.name)} in weekly report" value="${m.id}" ${selected.has(m.id)?'checked':''}></label></div>`
  }).join('')
  const svg=Weekly.chart(project,metric.id,start,type)
  const list=[...data.points].reverse().map(p=>`<div class="proof"><time datetime="${esc(p.at)}">${short(p.at)} · ${p.at.slice(11,16)}</time>
   <div><b>${esc(p.label)}</b><p>${esc(p.note)}</p><code>${esc(p.source)}</code></div>
   <strong>${p.value==null?'Missing':reading(p.value,metric.unit)}</strong></div>`).join('')
  root.dataset.view='monitor'
  root.innerHTML=`<div class="mon"><div data-hero>
   <div class="rowtools lead">
    <div class="intro"><h1>Insights</h1><select aria-label="Project" id="project">
     ${projects.map(p=>`<option value="${p.id}" ${p.id===project.id?'selected':''}>${esc(p.name)}</option>`).join('')}</select></div>
    <div class="actions"><div class="dates">
     <button data-shift="-7" aria-label="Previous week">${icon('left')}</button>
     <span>${icon('calendar')}${range(start,end)}<input aria-label="Choose a date to view its week" id="week" type="date" value="${start}" min="0002-01-01" max="9998-12-31"></span>
     <button data-shift="7" aria-label="Next week">${icon('right')}</button></div>
     <button class="accent" id="generate" aria-label="Weekly report">${icon('report')} Weekly report</button></div>
   </div>
   <div class="projectLinks"><a href="index.html#skills/${project.id}">Project skills</a><a href="${backLink}">${inCalendar?'Repository contributions':'Latest contributions'}</a></div>
   <div class="layout">
    <aside>
     <section class="side">
      <div class="info"><h2>Metrics</h2><small>Include in report</small></div>
      <div class="catalogue">${rows}</div>
      <div class="sidefoot meta-row"><small id="selection" aria-live="polite"></small><button class="textbutton" id="all"></button></div>
     </section>
     <details class="cmd"><summary>Agent Lead commands</summary><p class="sub">Run these commands from the agent-status repository.</p>
      <code id="chartCmd"></code><code id="weekCmd"></code></details>
    </aside>
    <section class="panel trend">
     <div class="rowtools chart-head"><h2 class="topic">${icon('chart')} Weekly trend</h2>
     <div class="actions"><div role="group" aria-label="Chart type" class="segments segmented">${['line','bar'].map(k=>`<button data-kind="${k}" aria-pressed="${type===k}">${k==='line'?'Line':'Bar'}</button>`).join('')}</div>
      <div role="group" aria-label="Download chart" class="segments"><button id="png" aria-label="Download PNG">${icon('down')} PNG</button><button id="svg" aria-label="Download SVG">SVG</button></div></div></div>
     <div class="summary">
      <div><small>Latest</small><span class="value">${value(data.latest)}</span></div>
      <div><small>Weekly average</small><span class="value">${value(data.mean)}</span></div>
      <div><small title="Difference between this week's average and last week's average">Vs. last week</small><span class="value ${outcome}">${delta==null?(data.mean==null?'—':'<small class="no-data">No prior data</small>'):(delta>0?'+':'')+value(delta,changeUnit)}</span></div>
     </div>
     <div class="figure" tabindex="0" role="region" aria-label="${esc(metric.name)} weekly chart">${svg}</div>
     <div class="caption">${esc(metric.description)}
     ${data.valid.length===0&&lastValid?' <button class="textbutton" id="latest">View latest week with data</button>':''}</div>
    </section>
    ${calendar(project,end,start)}
    <section class="panel evidence"><div class="info"><h2>Measurements <small>${esc(metric.name)}</small></h2><small>${count(data.points.length,'record')} · Taipei time</small></div>
     <div class="proofs">${list||'<div class="empty">No measurements this week.</div>'}</div></section>
    <div class="meta-row spaced"><small>Snapshot taken ${full(at)} at ${esc(at.slice(11,16))} · Weeks run Monday to Sunday in Taipei.</small>
     <button class="textbutton" id="lastWeek">Latest week with records</button></div>
   </div></div>
   ${reportDialog()}
   <div class="statusmsg" role="status"></div></div>`
  const $=selector=>root.querySelector(selector)
  const each=(sel,cb)=>root.querySelectorAll(sel).forEach(cb)
  const bind=(id,fn)=>{const btn=$('#'+id);if(btn)btn.onclick=fn}
  const go=loc=>{if(location.hash!==loc)location.hash=loc}
  const sync=()=>{
   const ids=reportIds()
   $('#generate').disabled=!ids.length
   $('#selection').textContent=`${ids.length} of ${project.metrics.length} selected`
   $('#all').textContent=ids.length===project.metrics.length?'Deselect all':'Select all'
   $('#chartCmd').textContent=`python3 -B monitor.py chart ${project.id} ${metric.id} --week ${start} --type ${type}`
   $('#weekCmd').textContent=ids.length?`python3 -B monitor.py weekly ${project.id} --metrics ${ids.join(',')} --week ${start} --type ${type}`:'Select at least one metric for your report.'
  }
  sync()
  $('#project').onchange=e=>go('#monitor/'+e.target.value)
  $('#week').onclick=e=>{try{e.target.showPicker?.()}catch{/* Native input handles the click. */}}
  $('#week').onchange=e=>{if(e.target.value&&e.target.validity.valid)go(hash(e.target.value))}
  each('[data-shift]',btn=>btn.onclick=()=>go(hash(day(start,Number(btn.dataset.shift)))))
  each('[data-kind]',btn=>btn.onclick=()=>go(hash(anchor,metric.id,btn.dataset.kind)))
  each('[data-metric]',btn=>btn.onclick=()=>go(hash(anchor,btn.dataset.metric)))
  const remember=()=>{
   sync()
   try{history.replaceState(null,'',hash())}catch{go(hash())}
  }
  each('.checkcol input',input=>input.onchange=()=>{if(input.checked)selected.add(input.value);else selected.delete(input.value);remember()})
  bind('all',()=>{
   const all=selected.size===project.metrics.length
   each('.checkcol input',i=>{i.checked=!all;if(all)selected.delete(i.value);else selected.add(i.value)})
   remember()
  })
  bind('latest',()=>go(hash(lastValid)))
  bind('lastWeek',()=>go(hash(newest)))
  const feedback=message=>{const el=$('.statusmsg');el.textContent=message;setTimeout(()=>el.textContent='',3200)}
  bind('svg',()=>save(`${file}-${metric.id}.svg`,svg,'image/svg+xml'))
  bind('png',async()=>{
   try{save(`${file}-${metric.id}.png`,await png(svg),'image/png')}
   catch{feedback('Couldn’t create a PNG. Try downloading the SVG.')}
  })
  bind('generate',()=>preview(root,project,reportIds(),start,type))
  each('[data-day]',btn=>{
   const show=()=>$('.hover').textContent=btn.title
   btn.onfocus=btn.onmouseenter=show
   btn.onclick=()=>{go(hash(btn.dataset.day));root.scrollIntoView()}
  })
  const listBox=$('.catalogue'),pick=$('.choice.active')
  if(pick && listBox.scrollHeight>listBox.clientHeight)
   listBox.scrollTop=pick.getBoundingClientRect().top-listBox.getBoundingClientRect().top-10
 }
 globalThis.Monitor={mount,reportDialog,preview,range}
})()
@@AGENT_STATUS_FILE@@ forge/weekly.js
// The dashboard and CLI both use this module. No local clock or DOM required.
;(function () {
  'use strict'
  const DAY = 86400000
  const iso = time => new Date(time).toISOString().slice(0, 10)

  const english = project => project

  // Work with calendar dates represented by UTC midnights, independent of the host zone.
  function period(day) {
    const time = Date.parse(day + 'T00:00:00Z')
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day) || !Number.isFinite(time) || iso(time) !== day)
      throw new RangeError('Enter a valid date in YYYY-MM-DD format.')
    const monday = time - (new Date(time).getUTCDay() + 6) % 7 * DAY
    const date = offset => iso(monday + offset * DAY)
    return {start: date(0), end: date(6), previousStart: date(-7), previousEnd: date(-1)}
  }

  const measured = p => Number.isFinite(p.value)
  const mean = rows => rows.length ? rows.reduce((sum, p) => sum + p.value, 0) / rows.length : null

  function stats(metric, day) {
    const {start, end, previousStart, previousEnd} = period(day)
    // Input timestamps already carry Taipei's +08:00. Keep the original order for ties.
    const between = (a, b) => metric.points.filter(p => {
      const date = p.at.slice(0, 10)
      return date >= a && date <= b
    }).sort((a, b) => Date.parse(a.at) - Date.parse(b.at))
    const points = between(start, end)
    const valid = points.filter(measured)
    const current = mean(valid)
    const previousMean = mean(between(previousStart, previousEnd).filter(measured))
    const delta = current === null || previousMean === null ? null : current - previousMean
    return {points, valid, mean: current, previousMean, delta, latest: valid.at(-1)?.value ?? null}
  }

  function coverage(project, day) {
    const {start, end} = period(day)
    let total = 0, valid = 0
    for (const metric of project.metrics) {
      const samples = stats(metric, start)
      total += samples.points.length
      valid += samples.valid.length
    }
    return {start, end, metrics: project.metrics.length, total, valid}
  }

  function findMetric(project, id) {
    const metric = project.metrics.find(m => m.id === id)
    if (!metric) throw new RangeError('Metric not found.')
    return metric
  }

  const clean = value => String(value ?? '').replace(/[\u0000-\u001f\ufffe\uffff]/g, ' ')
  const esc = value => clean(value).replace(/[&<>"']/g, c =>
    ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}[c]))
  const md = value => esc(value).replace(/[\\`*_{}\[\]|~!]/g, '\\$&')
  // Keep raw measurements in the evidence table. Round floating-point noise in summaries.
  const fmt = (value, digits = Number.isSafeInteger(value) ? 16 : 5) =>
    value === null ? '—' : String(Number(value.toPrecision(digits)))
  const signed = value => (value > 0 ? '+' : '') + fmt(value)
  const range = (start, end) => start + ' – ' + end
  const direction = m => m.better === 'higher' ? 'Higher is better' : m.better === 'lower' ? 'Lower is better' : 'For reference'
  const metricTitle = m => m.name + (m.unit ? ' (' + m.unit + ')' : '')
  const stamp = p => p.at.replace('T', ' ').replace(/\+08:00$/, '')

  // Cover the observed domain with readable grid steps. Bars always start at zero.
  function scale(rows, bars, top, bottom) {
    const values = rows.map(p => p.value)
    if (bars) values.push(0)
    let low = Math.min(...values), high = Math.max(...values)
    if (high === low) {
      const pad = Math.abs(low) * .05 || 1
      low -= pad
      high += pad
    }
    const raw = (high - low) / 5
    const factor = 10 ** Math.floor(Math.log10(raw))
    const step = [1, 2, 2.5, 5, 10].find(n => n * factor >= raw) * factor
    const from = Math.floor(low / step), to = Math.ceil(high / step)
    const ticks = Array.from({length: to - from + 1}, (_, i) => (from + i) * step)
    const digits = Math.min(15, Math.max(6, Math.ceil(Math.log10(Math.max(Math.abs(low), Math.abs(high)) / step)) + 2))
    return {ticks, digits, y: v => bottom - (v / step - from) / (to - from) * (bottom - top)}
  }

  // Allow for wide CJK labels and dense weeks without dropping observations.
  const textWidth = (label, size) => Array.from(clean(label)).reduce((n, c) =>
    n + size * (/[^\x20-\x7e]|[MW]/.test(c) ? 1.05 : .66), 0)
  const accent = '#0969da'
  const gray = '#59636e'
  function text(x, y, label, size = 14, anchor = 'middle', fill = gray, weight = 400, extra = '') {
    return `<text x="${x}" y="${y}" font-size="${size}" text-anchor="${anchor}" fill="${fill}" font-weight="${weight}"${extra}>${esc(label)}</text>`
  }

  function chart(project, metricId, day, type = 'line') {
    project = english(project)
    if (!['line', 'bar'].includes(type)) throw new RangeError('Chart type must be line or bar.')
    const m = findMetric(project, metricId)
    const {start, end} = period(day)
    const {points, valid} = stats(m, day)
    const bars = type === 'bar'
    const title = metricTitle(m)
    const kind = bars ? 'Bar chart' : 'Line chart'
    const caption = `${project.name} · ${kind} · ${direction(m)}`
    const missing = points.length - valid.length
    const count = `${valid.length} / ${points.length} valid` + (missing ? ` · ${missing} missing` : '')
    const height = 378
    const axis = valid.length ? scale(valid, bars, 100, 286) : {ticks: [], digits: 6}
    const format = n => fmt(n, axis.digits)
    const left = Math.ceil(Math.max(68,
      ...axis.ticks.map(v => textWidth(format(v), 14) + 34)))
    const minSlot = Math.max(60, ...points.map(p =>
      14 + Math.max(textWidth(p.label, 14), measured(p) ? textWidth(format(p.value), 14) : 32)))
    const width = Math.ceil(Math.max(860, left + points.length * minSlot + 22,
      textWidth(title, 22) + 305, textWidth(caption, 14) + textWidth(count, 14) + 65))
    const right = width - 22
    const slot = (right - left) / Math.max(points.length, 1)
    const x = i => left + (i + .5) * slot
    const body = [
      text(22, 33, title, 22, 'start', '#1f2328', 650),
      text(22, 58, caption, 14, 'start'),
      text(right, 32, range(start, end), 16, 'end', '#1f2328', 550),
      text(right, 58, count, 14, 'end')
    ]
    if (!valid.length) {
      body.push(text(width / 2, 188, points.length ? 'All values missing this week' : 'No observations this week', 18))
    }
    for (const tick of axis.ticks) {
      const y = axis.y(tick)
      body.push(`<path d="M${left} ${y}H${right}" stroke="${tick ? '#d1d9e0' : '#818b98'}"/>`,
        text(left - 13, y + 5, format(tick), 14, 'end'))
    }
    // A new subpath after every gap prevents interpolation over unmeasured runs.
    let path = ''
    points.forEach((p, i) => {
      if (!bars && measured(p)) path += (i && measured(points[i - 1]) ? 'L' : 'M') + x(i) + ' ' + axis.y(p.value)
    })
    if (path) body.push(`<path d="${path}" fill="none" stroke="${accent}" stroke-width="2.8" stroke-linejoin="round"/>`)
    points.forEach((p, i) => {
      const cx = x(i)
      const value = measured(p) ? p.value + ' ' + m.unit : 'Missing'
      body.push(`<g><title>${esc([p.label, stamp(p), value, p.note, p.source].filter(Boolean).join(' · '))}</title>`)
      body.push(text(cx, 334, p.label, 14, 'middle', '#1f2328', 600),
        text(cx, 355, p.at.slice(5, 10).replace('-', '/'), 13))
      if (!measured(p)) {
        body.push(text(cx, 309, 'Missing', 13, 'middle', '#7d4e00', 550))
      } else {
        const y = axis.y(p.value)
        if (bars) {
          const zero = axis.y(0), w = Math.min(58, slot * .55)
          const h = Math.abs(y - zero)
          body.push(`<rect x="${cx - w / 2}" y="${h ? Math.min(y, zero) : zero - 1}" width="${w}" height="${h || 2}" rx="3" fill="${accent}"/>`)
        } else {
          if (p === valid.at(-1)) body.push(`<circle cx="${cx}" cy="${y}" r="10" fill="${accent}" opacity=".14"/>`)
          body.push(`<circle cx="${cx}" cy="${y}" r="5" fill="white" stroke="${accent}" stroke-width="3"/>`)
        }
        const below = bars ? p.value < 0 : [points[i-1], points[i+1]].some(q => q && measured(q) && q.value > p.value)
        body.push(text(cx, y + (below ? 23 : -13), format(p.value), 14, 'middle', '#0550ae', 650,
          ' paint-order="stroke" stroke="white" stroke-width="4"'))
      }
      body.push('</g>')
    })
    const label = `${project.name} · ${title} · ${kind} · ${range(start, end)}`
    return `<svg xmlns="http://www.w3.org/2000/svg" class="weekly-chart" data-type="${type}" role="img" aria-label="${esc(label)}" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" font-family="-apple-system, BlinkMacSystemFont, Segoe UI, Helvetica, Arial, sans-serif"><title>${esc(label)}</title><desc>${esc(count)}. Observations follow Taipei time. Gaps indicate missing values.</desc><rect width="100%" height="100%" fill="white"/>${body.join('')}</svg>`
  }

  function quantity(value, unit) {
    const singular = {'PRs': 'PR', 'runs': 'run', 'tokens': 'token', 'pts': 'pt', 'percentage points': 'percentage point'}
    if (Math.abs(value) === 1 && Object.hasOwn(singular, unit)) unit = singular[unit]
    return fmt(value) + (unit === '%' ? '%' : unit ? ' ' + unit : '')
  }

  function summarize(m, s) {
    const {points, valid, delta, latest} = s
    const missing = points.length - valid.length
    const unit = m.unit === '%' ? 'percentage points' : m.unit
    const weekly = delta !== null
    const change = weekly ? delta : valid.length > 1 ? latest - valid[0].value : null
    const worse = change !== null && (m.better === 'higher' && change < 0 || m.better === 'lower' && change > 0)
    const alert = worse || !valid.length || missing > 0
    let summary
    if (!valid.length) summary = points.length ? 'No valid measurements this week.' : 'No observations this week.'
    else if (change === null) summary = `One measurement of ${quantity(latest, m.unit)}. No valid measurements last week.`
    else {
      const basis = weekly ? 'The weekly mean' : 'The value'
      const span = weekly ? 'compared with last week' : `from ${valid[0].label} to ${valid.at(-1).label}`
      const move = change === 0 ? 'held steady' : (change > 0 ? 'rose by ' : 'fell by ') + quantity(Math.abs(change), unit)
      const verdict = worse ? ' Performance declined.' : change && m.better !== 'neutral' ? ' Performance improved.' : ''
      summary = `${basis} ${move} ${span}.` + verdict + (weekly ? '' : ' No valid measurements last week.')
    }
    if (missing) summary += ` ${missing} missing ${missing === 1 ? 'value' : 'values'}.`
    return {summary, alert}
  }

  function prepare(project, ids, day) {
    const {start, end, previousStart, previousEnd} = period(day)
    const rows = Array.from(new Set(ids), id => {
      const m = findMetric(project, id)
      const s = stats(m, day)
      return {m, s, ...summarize(m, s)}
    })
    const alerts = rows.filter(row => row.alert).length
    return {
      rows, title: project.name + ' weekly report', dates: range(start, end),
      subtitle: `Taipei time (UTC+8) · Previous week ${range(previousStart, previousEnd)}`,
      headline: rows.length ? `${rows.length} ${rows.length === 1 ? 'metric' : 'metrics'} · ${alerts} ${alerts === 1 ? 'needs' : 'need'} attention` : 'No metrics selected'
    }
  }

  const guidance = 'Each valid measurement counts equally toward the weekly mean. Missing values are excluded. Change compares this week’s mean with last week’s mean. Differences between percentages are in percentage points (pp).'
  const style = `
    *{box-sizing:border-box}
    body{margin:auto;max-width:1050px;padding:36px 30px;background:white;color:#1f2328;font:14px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
    header,footer,p,dl,h1,h2{margin:0}
    header{padding:0 4px 22px}header b{color:#0969da;font-size:14px;font-weight:600}
    h1{font-size:26px;line-height:1.25;font-weight:600;margin:6px 0}h2{font-size:14px;font-weight:600;background:#f6f8fa;border-radius:6px 6px 0 0}
    aside,section{background:white;border:1px solid #d1d9e0;border-radius:6px;margin-bottom:16px;scroll-margin-block:12px}
    aside h2,aside p,aside small{display:block;padding:12px 16px}aside p,aside small{border-top:1px solid #d1d9e0}
    a{color:#0969da;margin-right:8px;font-weight:600;text-decoration:none}a:hover,a:focus-visible{text-decoration:underline}
    strong{color:#633c01;font-size:12px;font-weight:500;background:#fff8c5;border:1px solid #d4a72c66;padding:1px 7px;border-radius:2em;display:inline-block;margin-right:8px}
    small,footer,section p{color:#59636e;font-size:13px}
    section{padding:10px 20px 18px}section p{padding:0 4px 12px}
    .plot svg{width:100%;height:auto;display:block}
    dl{display:grid;grid-template-columns:repeat(5,1fr);padding:14px 6px;border-block:1px solid #d1d9e0}
    dl div{padding:0 12px;border-left:1px solid #d1d9e0}dl div:first-child{border:0}
    dt{font-size:13px;color:#59636e}dd{margin:3px 0 0;font-size:19px;font-weight:600}dl div:first-child dd{color:#0969da}
    table{width:100%;border-collapse:collapse;text-align:left;table-layout:fixed;font-size:13px}
    caption{font-size:15px;font-weight:600;text-align:left;padding:16px 4px 6px}
    th,td{padding:9px 6px;vertical-align:top;border-bottom:1px solid #d1d9e0}
    th{color:#1f2328;background:#f6f8fa;font-weight:600}th:first-child{width:26%}th:nth-child(2){width:18%}
    td small,code{display:block;font-size:12px;color:#59636e}
    @media print{
      @page{margin:13mm}body{background:white;padding:0;font-size:12px}
      section,aside{padding:0;border:0}
      .plot,dl,tr,aside p{break-inside:avoid}caption,h2,.plot{break-after:avoid}
      th,td{padding:5px}dl div{padding:0 7px}dd{font-size:15px}
    }`

  function report(project, metricIds, day, type = 'line') {
    project = english(project)
    const {rows, title, dates, subtitle, headline} = prepare(project, metricIds, day)
    const summaries = rows.map(({m, alert, summary}, i) =>
      `<p><a href="#m${i}">${esc(m.name)}</a> ${alert ? '<strong>Needs attention</strong> ' : ''}${esc(summary)}</p>`)
    const sections = rows.map(({m, s}, i) => {
      const data = [['Weekly mean', fmt(s.mean)], ['Latest value', fmt(s.latest)], ['Previous mean', fmt(s.previousMean)],
        [m.unit === '%' ? 'Change (pp)' : 'Change', signed(s.delta)], ['Valid / total', s.valid.length + ' / ' + s.points.length]]
      const records = s.points.map(p => `<tr><td>${esc(p.label)}<small>${esc(stamp(p))}</small></td><td>${measured(p) ? p.value : 'Missing'}</td><td>${esc(p.note)}<code>${esc(p.source)}</code></td></tr>`)
      return `<section id="m${i}" aria-label="${esc(m.name)}">
<div class="plot">${chart(project, m.id, day, type)}</div>
<p>${esc(m.description)}</p>
<dl>${data.map(([name, value]) => `<div><dt>${name}</dt><dd>${value}</dd></div>`).join('')}</dl>
${records.length ? `<table><caption>Observations this week</caption><thead><tr><th>Observation and time</th><th>Value${m.unit ? ' (' + esc(m.unit) + ')' : ''}</th><th>Notes and source</th></tr></thead><tbody>${records.join('')}</tbody></table>` : ''}
</section>`
    })
    return `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>${esc(title)} · ${dates}</title><style>${style}</style></head><body>
<header><b>agent-status / ${dates}</b><h1>${esc(title)}</h1><small>${subtitle}</small></header>
<main><aside><h2>${headline}</h2>${summaries.join('')}<small>${guidance}</small></aside>
${sections.join('\n')}</main><footer>agent-status · Read-only offline report · Charts follow observation order. Tables show the original values.</footer></body></html>\n`
  }

  function markdown(project, metricIds, day) {
    project = english(project)
    const {rows, title, dates, subtitle, headline} = prepare(project, metricIds, day)
    const lines = [`# ${md(title)} · ${dates}`, '', subtitle, '', headline, '', guidance, '']
    for (const {m, s, alert, summary} of rows) {
      lines.push(`## ${md(metricTitle(m))} · ${direction(m)}`, '',
        (alert ? '**Needs attention** ' : '') + md(summary), '',
        `Weekly mean ${fmt(s.mean)} · Latest value ${fmt(s.latest)} · Previous mean ${fmt(s.previousMean)} · Change${m.unit === '%' ? ' (pp)' : ''} ${signed(s.delta)} · Valid ${s.valid.length}/${s.points.length}`, '')
      if (m.description) lines.push(md(m.description), '')
      if (!s.points.length) continue
      lines.push('| Observation | Taipei time | Value | Notes | Source |', '|---|---|---:|---|---|')
      for (const p of s.points) {
        lines.push('| ' + [p.label, stamp(p), measured(p) ? p.value : 'Missing', p.note, p.source].map(md).join(' | ') + ' |')
      }
      lines.push('')
    }
    return lines.join('\n')
  }

  const weekly = {english, period, stats, coverage, chart, report, markdown}
  globalThis.Weekly = weekly
  if (typeof module !== 'undefined' && module.exports) module.exports = weekly
})()
@@AGENT_STATUS_FILE@@ forge/swarm.js
// Read-only relative feed. File exports stay self-contained and never request a network.
const Swarm=(()=>{
 const pages=['swarm','brain','experiments']
 const titles={swarm:'Swarm',brain:'Brain',experiments:'Experiments'}
 const groups=Object.create(null)
 const projectID=id=>typeof id==='string'&&/^[a-z][a-z0-9-]{0,63}$/.test(id)&&!['all','prototype','constructor'].includes(id)
 function syncGroups(){
  for(const k of Object.keys(groups))delete groups[k]
  groups.all='All projects'
  for(const p of projects)if(projectID(p.id))groups[p.id]=p.name
  for(const r of [feed.guide,...feed.runs,...feed.brain,...feed.experiments]){
   if(projectID(r?.project))groups[r.project]??=r.project
  }
  if(projectID(project))groups[project]??=project
 }
 const noun={swarm:'run',brain:'memory record',experiments:'round'}
 const polling=document.documentElement.hasAttribute('data-live')&&location.protocol==='http:'&&['localhost','127.0.0.1'].includes(location.hostname)
 const how=()=>link('docs/swarm.md','Set up a swarm export')
 let feed=D.swarm, page, project, target, limit=10, generation=0, timer, request
 syncGroups()
 let connected=false, failed=false, painted='', current
 const label=s=>s==='hold'?'HOLD':s[0].toUpperCase()+s.slice(1)
 const shade=s=>({passed:'green',verified:'green',running:'green',failed:'red',withdrawn:'red',hold:'orange',stale:'orange',avoid:'orange',candidate:'purple',acknowledged:'purple'}[s]||'')
 const status=s=>pill(label(s),shade(s))
 const round=r=>Number.isSafeInteger(r.round)?'R'+r.round:''
 const when=t=>typeof t==='string'&&Number.isFinite(Date.parse(t))?Discovery.localStamp(t).slice(5,19).replace('T',' '):'—'
 const options=(pairs,selected)=>pairs.map(([id,t])=>`<option value="${esc(id)}" ${id===selected?'selected':''}>${esc(t)}</option>`).join('')
 const url=(p,r,group=r.project)=>'#'+p+'/'+encodeURIComponent(group)+'/'+encodeURIComponent(r.id)
 const jump=(p,r,text)=>`<a href="${esc(url(p,r))}">${esc(text)} ${icon('arrow-right',13)}</a>`
 const skill=s=>{
  const entry=library.find(x=>x.name===s)
  return entry?link(entry.file.path,s):esc(s)
 }
 const matches=r=>project==='all'||r.project===project
 const dated=()=>Date.now()-Date.parse(feed.at)
 const live=()=>connected&&!failed&&dated()>=-10000&&dated()<35000
 const shown=s=>polling&&!live()&&['running','reserved'].includes(s)?'stale':s
 const source=(k,value)=>`<div class="sw-source"><strong>${esc(k)}</strong><code>${esc(value)}</code>${copyBtn(value,'Copy value')}</div>`
 function stampFeed(){
  const state=!polling?'Snapshot':live()?'Live':failed||connected?'Stale':'Snapshot'
  $('sw-stamp').innerHTML=`<i class="sw-dot ${live()?'on':state==='Stale'?'late':''}"></i><b>${state}</b> · ${when(feed.at)} UTC+08:00`
  $('sw-stamp').title=live()?'Refreshed every 10 seconds while visible':polling?'Last available reading. Live job counts are hidden.':'Embedded snapshot. Automatic refresh is off.'
 }
 function stats(parts){
  return `<div class="box sw-stats">${parts.map(([g,name,value,href])=>{
   const tag=href?'a':'div'
   return `<${tag} ${href?'href="'+esc(href)+'"':''}>${icon(g)}<span>${esc(name)}</span><strong>${esc(value)}</strong></${tag}>`
  }).join('')}</div>`
 }
 function overview(rows){
  const tally=s=>rows.filter(r=>r.status===s).length
  if(page==='brain'){
   const linked=rows.reduce((n,r)=>n+(r.linkedMemoryCount||0),0)
   return stats([['stack','Records',rows.length],['verified','Verified',tally('verified')],['alert','Avoid / withdrawn',tally('avoid')+tally('withdrawn')],['paperclip','Dispatch links',linked]])+
    `<p class="sw-note">Review the scope and evidence before reusing a finding. A dispatch link only records a reference.</p>`
  }
  if(page==='experiments'){
   return stats([['beaker','Rounds',rows.length],['git-compare','With measurements',rows.filter(r=>r.metrics.length).length],['stop','On hold',tally('hold')],['feed-rocket','Confirmed releases',rows.filter(r=>r.released===true).length]])+
    `<p class="sw-note">Each round uses its own comparison. Check the column names before comparing versions. ${projects.some(p=>p.id===project)?btn('#monitor/'+project,'graph','View trends'):''}</p>`
  }
  const g=feed.guide, lead=g?.id&&matches(g)?g:null
  const incomplete=r=>['stale','unknown'].includes(r.status)||r.agents.some(a=>['unknown','stale'].includes(a.status))
  const gaps=rows.filter(incomplete)
  const history=rows.length>0&&rows.every(r=>r.source==='PR history')
  const visible=live()&&rows.length>0&&!history&&!feed.skipped&&!feed.truncated&&!gaps.length
  const active=live()?rows.flatMap(r=>r.agents.filter(a=>a.status==='running').map(a=>({r,a}))):[]
  const seen=new Map()
  for(const {r,a} of active){
   if(!a.skill||!r.guideId)continue
   const key=[r.project,r.guideId,a.id,a.skill].join('/')
   if(!seen.has(key))seen.set(key,[])
   seen.get(key).push({r,a})
  }
  const repeat=[...seen.values()].filter(h=>h.length>1)
  const dayOf=t=>Discovery.localStamp(t).slice(0,10)
  const today=dayOf(new Date().toISOString())
  const done=rows.filter(r=>r.endedAt&&dayOf(r.endedAt)===today)
  const todayRounds=new Set(done.filter(r=>r.round).map(r=>r.project+'/'+r.round))
  const trials=feed.experiments.filter(r=>matches(r)&&todayRounds.has(r.project+'/'+r.round))
  const pending=rows.filter(r=>['unknown','stale','failed'].includes(shown(r.status)))
  const reviewed=trials.filter(t=>t.status==='passed')
  const news=reviewed.map(t=>{
   const m=t.metrics.find(m=>m.better!=='neutral'&&m.a!=null&&m.b!=null)
   const result=m?`${m.label} ${number(m.a)} → ${number(m.b)} ${m.unit}`:t.title
   return jump('experiments',t,round(t)+' · '+result)+(t.released===true?' (released)':t.released===false?' (unreleased)':' (release unknown)')
  })
  const insight=`<div class="sw-day">${icon('check-circle')} <b>Passed today</b> ${news.join(' · ')||'No confirmed passes in the recorded runs.'} <a href="#contributions">Calendar ${icon('arrow-up-right',12)}</a></div>`
  const highlights=history?stats([['git-pull-request','PR events',rows.length],['calendar','Events today',done.length],['check-circle','Checks passed',tally('passed')],['stop','Checks failed',tally('failed')]])+
   '<p class="sw-note">Showing historical pull request events. Import a run to see job dependencies and activity.</p>':stats([['people','Active jobs',visible?active.length:'—'],['check-circle','Runs closed today',done.length],['stop','Today’s rounds on hold',trials.filter(t=>t.status==='hold').length],['git-branch','Possible overlaps',visible?repeat.length:'—']])
  const basis=lead&&feed.experiments.find(r=>r.round===lead.basisRound&&r.project===lead.project)
  const guide=!lead?`<div class="sw-note flex"><span class="grow">No current guide. ${how()}.</span><button class="btn sw-action" id="sw-brief">${icon('milestone')} Draft guidance</button></div>`:
   `<section class="box sw-guide">
    <div class="sw-lead">${icon('workflow',20)}<div class="grow">
     <div class="flex"><b>Agent Lead</b><code>${esc(lead.id)}</code>${status(lead.status)}<small>${esc(groups[lead.project])} · ${when(lead.reportedAt||lead.ackAt||lead.issuedAt)} UTC+08:00</small></div>
     <h2>${esc(lead.title)}</h2><p>${esc(lead.summary)}</p>
    </div><button class="btn sw-action" id="sw-brief">${icon('milestone')} Draft guidance</button></div>
    ${basis?`<div class="sw-basis">${status(basis.status)} ${jump('experiments',basis,round(basis)+' · '+basis.title)}<span>${esc(basis.summary)}</span></div>`:''}
   </section>`
  const alerts=[
   ...(live()&&gaps.length?[`${icon('alert')} Incomplete job evidence in ${count(gaps.length,'run')}. Live totals are unavailable.`]:[]),
   ...active.map(({a,r})=>`${icon('pulse')} ${jump('swarm',r,a.title+' · '+(a.skill||a.id))}`),
   ...repeat.map(set=>`${icon('alert')} Same role and skill under one guide. Check for repeated work. ${set.map(({r})=>jump('swarm',r,r.id)).join(' ')}`),
   ...pending.slice(0,5).map(r=>`${status(shown(r.status))} ${jump('swarm',r,r.id)}`)
  ]
  return highlights+guide+(history?'':insight)+(alerts.length?`<div class="sw-alerts">${alerts.map(h=>'<div>'+h+'</div>').join('')}</div>`:'')
 }
 function related(r){
  if(!r.round)return ''
  const items=[]
  for(const [p,collection] of [['swarm',feed.runs],['brain',feed.brain],['experiments',feed.experiments]]){
   if(p===page)continue
   const matches=collection.filter(x=>r.round===x.round&&x.project===r.project)
   if(matches.length)items.push(jump(p,matches[0],titles[p]+' · '+round(r)))
  }
  return items.length?`<div class="sw-links flex">${items.join('')}</div>`:''
 }
 function run(r){
  // Topological layers expose both parallel jobs and actual predecessor IDs.
  const stages=[], assigned=new Set()
  while(assigned.size<r.agents.length){
   const layer=r.agents.filter(a=>!assigned.has(a.id)&&a.after.every(id=>assigned.has(id)))
   if(!layer.length)break
   for(const a of layer)assigned.add(a.id)
   stages.push(layer)
  }
  const decision=r.round&&feed.experiments.find(x=>r.round===x.round&&x.project===r.project)
  const date=r.endedAt||r.startedAt||r.reservedAt
  return `<div class="sw-body">
   <div class="flex sw-meta">${icon('clock')} ${when(date)} UTC+08:00 · ${esc(r.guideId||r.source)} · ${count(r.agents.length,'job')}
   ${r.startedAt&&r.endedAt?' · '+((Date.parse(r.endedAt)-Date.parse(r.startedAt))/1000).toFixed(2)+' s':''}</div>
   ${stages.map((layer,i)=>`<div class="sw-stage">
    <h3>${icon('workflow')} Step ${i+1} ${layer.length>1?'· '+layer.length+' independent jobs':''}</h3>
    ${layer.map(a=>`<div class="sw-job">${avatar(a.id,28)}<div class="grow">
     <div class="flex"><b>${esc(a.title)}</b>${status(shown(a.status))}</div>
     <span>${skill(a.skill||'Unassigned')}${a.after.length?' · After '+esc(a.after.join(', ')):''}</span>
    </div><small>${esc(a.provider||'—')}<br>${when(a.at).slice(-8)}</small></div>`).join('')}
   </div>`).join('')||'<p>No acknowledged job details are available.</p>'}
   ${decision?`<div class="sw-result"><b>Experiment decision</b> ${status(decision.status)}<p>${esc(decision.summary)}</p></div>`:''}
   ${related(r)}${source(r.source,r.id)}${r.source==='PR history'&&/^pr-[0-9]+-[0-9]+$/.test(r.id)?btn('#pr/'+r.id.split('-')[1],'git-pull-request','View pull request'):''}
   ${r.digest?source('Receipt SHA-256',r.digest):''}
  </div>`
 }
 function memory(r){
  return `<div class="sw-body"><p class="sw-meta">${esc(r.scope)}</p>
    <p class="sw-summary">${esc(r.summary)}</p>
    <h3>Evidence</h3><ul>${r.evidence.map(t=>`<li>${esc(t)}</li>`).join('')||'<li>No evidence provided.</li>'}</ul>
    <h3>Related skills</h3><div class="flex sw-skills">${r.skills.map(s=>`<span>${icon('book')} ${skill(s)}</span>`).join('')||'No linked skills'}</div>
    ${related(r)}${source('Record',r.id)}${source('Source',r.source)}</div>`
 }
 const number=n=>!Number.isFinite(n)?'—':n.toLocaleString('en-US',{maximumFractionDigits:3})
 function metric(m){
  const max=Math.max(Math.abs(m.a||0),Math.abs(m.b||0))
  const delta=m.a==null||m.b==null?null:m.b-m.a
  const sign=!delta||m.better==='neutral'?'':(delta>0)===(m.better==='higher')?'green':'red'
  const bar=(n,c)=>`<td>${number(n)}<div class="sw-rail"><i class="${c}" style="width:${max?100*Math.abs(n||0)/max:0}%"></i></div></td>`
  return `<tr><th>${esc(m.label)} <small>${esc(m.unit)} ${({lower:'↓',higher:'↑'})[m.better]||''}</small></th>
     ${bar(m.a,'first')}${bar(m.b,'second')}<td class="${sign}">${delta>0?'+':''}${number(delta)}</td></tr>`
 }
 function comparison(r){
  return `<div class="sw-body"><div class="flex"><b>Decision</b> ${status(r.status)} <span class="muted">${r.released==null?'Release unknown':r.released?'Released':'Not released'}</span></div>
    <p class="sw-summary">${esc(r.summary)}</p>
    ${r.metrics.length?`<table class="sw-metrics"><thead><tr><th>Measure</th><th><i></i>A · ${esc(r.aLabel)}</th><th><i></i>B · ${esc(r.bLabel)}</th><th>B − A</th></tr></thead>
    <tbody>${r.metrics.map(metric).join('')}</tbody></table>
    <small>Bars scale within each row. Arrows show the preferred direction. A dash means no measurement.</small>`:'<p class="sw-note">No structured measurement is available for this round.</p>'}
    ${related(r)}${source('Source',r.source)}</div>`
 }
 function row(r,selected){
  const secondary=page==='swarm'?count(r.agents.length,'job')+' · '+when(r.endedAt||r.startedAt||r.reservedAt):
   page==='experiments'?r.metrics.length?count(r.metrics.length,'measure'):'Summary only':r.scope
  return `<a class="sw-row" ${selected?'aria-current="true"':''} href="${esc(url(page,r))}">
   <div class="flex"><small>${esc(groups[r.project])} ${round(r)}</small>${status(shown(r.status))}</div>
   <b>${esc(r.title)}</b><small>${esc(secondary)}</small></a>`
 }
 function list(){
  const query=$('sw-search').value.trim().toLowerCase(), state=$('sw-status').value
  const items=collection().filter(r=>(state==='all'||state===shown(r.status))&&(!query||JSON.stringify(r).toLowerCase().includes(query)))
  const selected=items.find(r=>r.id===target)||items[0]
  const size=Math.max(limit,items.indexOf(selected)+1)
  current=selected
  $('sw-count').textContent=count(items.length,page==='swarm'&&items.length&&items.every(r=>r.source==='PR history')?'PR event':noun[page])
  $('sw-rows').innerHTML=items.slice(0,size).map(r=>row(r,r===selected)).join('')+
   (items.length>size?`<button id="sw-more">Show more ${icon('chevron-down')}</button>`:'')
  if($('sw-more'))$('sw-more').onclick=()=>{limit=size+10;list();document.querySelectorAll('.sw-row')[size]?.focus()}
  const empty={swarm:'Open a pull request to see its recorded events, or import a run with job dependencies.',brain:'Add a scoped finding, its evidence and the skills it applies to.',experiments:'Add an experiment round with a decision and optional baseline and candidate measurements.'}
  $('sw-detail').innerHTML=!collection().length?`<div class="sw-empty">${icon('book',24)}<h2>No ${noun[page]}s yet</h2><p>${empty[page]}</p>${how()}</div>`:!selected?`<div class="sw-empty">${icon('search',24)} <h2>No matching ${noun[page]}s</h2><button class="btn" id="sw-reset">Clear filters</button></div>`:
    `<div class="boxTop"><div class="grow"><small>${esc(groups[selected.project])} ${round(selected)} · ${page==='swarm'?'Execution':page==='brain'?'Shared memory':'Experiment'}</small>
     <h2>${esc(selected.title)}</h2></div>${status(shown(selected.status))}</div>${({swarm:run,brain:memory,experiments:comparison})[page](selected)}`
  if($('sw-reset'))$('sw-reset').onclick=()=>{$('sw-search').value='';$('sw-status').value='all';list()}
 }
 function brief(){
  const g=feed.guide&&matches(feed.guide)?feed.guide:null
  const basis=g&&feed.experiments.find(r=>r.project===g.project&&r.round===g.basisRound)
  const scope=g?.project||(project==='all'?'agent-status':project)
  const dialog=$('sw-dialog')
  dialog.innerHTML=`<div class="flex"><h2 id="sw-label">Draft Lead guidance</h2><span class="spacer"></span>${ib('sw-dismiss','x','Close')}</div>
   <p>Prepare a handoff for ${esc(groups[scope]||scope)}${g?' · '+esc(g.id):''}${basis?' · '+round(basis):''}. Describe the evidence, the next test and what must stay unchanged.</p>
   <form id="sw-form">${[['topic','Topic',g?.title||''],['observation','Observed evidence',basis?.summary||''],['direction','Next experiment',''],['guard','Guardrail','Preserve the baseline, isolate the change and independently check for regressions.']].map(([key,t,value])=>
    `<label for="sw-${key}">${t}</label><textarea id="sw-${key}" name="${key}" rows="2" required maxlength="1400">${esc(value)}</textarea>`).join('')}
    <p>Download the JSON draft, review it and share it with the lead manually. This page sends nothing and starts no jobs.</p>
    <div class="flex"><span class="spacer"></span><button class="btn sw-action" id="sw-download">${icon('download')} Download draft</button></div></form>`
  $('sw-dismiss').onclick=()=>dialog.close()
  $('sw-form').onsubmit=e=>{
   e.preventDefault()
   const draft={project:scope,guideId:g?.id||null,basis:basis?.round||null}
   for(const [k,v] of new FormData(e.target)){
    draft[k]=v.trim().replace(/\s+/g,' ')
    if(!draft[k]){e.target.elements[k].focus();return}
   }
   const a=document.createElement('a')
   a.download='brief.json'
   a.href=URL.createObjectURL(new Blob([JSON.stringify(draft,null,2)],{type:'application/json'}))
   document.body.append(a);a.click();a.remove()
   setTimeout(()=>URL.revokeObjectURL(a.href),30000)
   dialog.close()
   toast('Draft downloaded. Nothing sent.')
  }
  dialog.showModal()
  $(g?'sw-direction':'sw-topic').focus()
 }
 const collection=()=>feed[page==='swarm'?'runs':page].filter(matches)
 function paint(){
  stampFeed()
  const key=feed.revision+'/'+live()+'/'+Discovery.localStamp(new Date().toISOString()).slice(0,10)
  if(painted===key)return
  painted=key
  syncGroups()
  $('sw-project').innerHTML=options(Object.entries(groups),project)
  const rows=collection()
  const s=$('sw-status'),states=[...new Set(rows.map(r=>shown(r.status)))].sort()
  s.innerHTML=options([['all','All statuses'],...states.map(x=>[x,label(x)])],s.value)
  const warnings=[]
  if(feed.unavailable.length)warnings.push('Unavailable · '+feed.unavailable.join(', '))
  if(page==='swarm'){
   if(feed.skipped)warnings.push('Unverified entries · '+feed.skipped)
   if(feed.truncated)warnings.push('Bounded history · older runs omitted')
  }
  $('sw-overview').innerHTML=(warnings.length?`<div class="sw-note orange">${esc(warnings.join(' · '))}</div>`:'')+overview(rows)
  if($('sw-brief'))$('sw-brief').onclick=brief
  list()
 }
 async function poll(){
  if(!polling||document.hidden||request||!pages.includes(page))return
  const turn=generation, controller=new AbortController()
  request=controller
  const timeout=setTimeout(()=>controller.abort(),6000)
  try{
   const endpoint=new URL('swarm.json',location.href)
   if(endpoint.origin!==location.origin||!endpoint.pathname.endsWith('/local-view/swarm.json'))throw Error()
   const res=await fetch(endpoint,{signal:controller.signal,cache:'no-store',redirect:'error',mode:'same-origin'})
   if(!res.ok)throw Error()
   const body=await res.text()
   if(body.length>2097152)throw Error()
   const next=JSON.parse(body)
   if(turn!==generation)return
   if(next.schema!==feed.schema||!Number.isFinite(Date.parse(next.at))||Date.parse(next.at)<Date.parse(feed.at)||
      !['runs','brain','experiments','unavailable'].every(k=>Array.isArray(next[k]))||next.unavailable.length)throw Error()
   if(![...next.runs,...next.brain,...next.experiments,...(next.guide?[next.guide]:[])].every(r=>
      projectID(r.project)&&typeof r.id==='string'&&typeof r.status==='string'&&r.status))throw Error()
   if(!next.runs.every(r=>(!r.endedAt||Number.isFinite(Date.parse(r.endedAt)))&&Array.isArray(r.agents)&&
      r.agents.every(a=>typeof a.status==='string'&&a.status&&Array.isArray(a.after)))||
      !next.brain.every(r=>Array.isArray(r.skills)&&Array.isArray(r.evidence))||!next.experiments.every(r=>Array.isArray(r.metrics)&&r.metrics.every(m=>m&&[m.a,m.b].every(v=>v==null||Number.isFinite(v)))))throw Error()
   connected=true;failed=false;feed=next
  }catch{if(turn===generation)failed=true}
  finally{
   clearTimeout(timeout)
   if(turn===generation){request=null;paint()}
  }
 }
 function leave(){
  generation++
  request?.abort();request=null;clearInterval(timer)
  document.removeEventListener('visibilitychange',poll)
  $('sw-dialog')?.close()
  painted=''
 }
 function mount(key,args,entering){
  const next=projectID(args[0])&&Object.hasOwn(groups,args[0])?args[0]:'all'
  const keep=!entering&&(project===next||project==='all')&&$('sw-search')&&[...document.querySelectorAll('a.sw-row')].some(a=>a.hash===location.hash)
  const filter=keep?[$('sw-search').value,$('sw-status').value]:['','']
  const y=$('sw-rows')?.scrollTop||0
  page=key;project=next;target=args[1]
  if(!keep)limit=10
  app.innerHTML=`<div class="sw-console">${head(titles[key],`<div class="flex"><span id="sw-stamp"></span>${polling?ib('sw-refresh','history','Refresh now'):''}<select id="sw-project" aria-label="Project">${options(Object.entries(groups),next)}</select></div>`)}
    <div id="sw-overview"></div><div class="sw-split">
     <section class="box sw-browser"><div class="boxTop"><b id="sw-count"></b><span class="spacer"></span><select id="sw-status" aria-label="Status"></select>
      <label>${icon('search')}<input type="search" id="sw-search" placeholder="Search ${noun[page]}s" aria-label="Search ${noun[page]}s"></label></div>
      <div id="sw-rows"></div></section>
     <section class="box" id="sw-detail" tabindex="-1" aria-label="Selected record"></section></div>
     <div class="sw-bottom">${link('docs/swarm.md','Swarm data format and handoffs')} · <a href="#contributions">Contributions & weekly reports</a></div>
    <dialog id="sw-dialog" aria-labelledby="sw-label"></dialog></div>`
  $('sw-project').onchange=e=>{location.hash=key+'/'+e.target.value}
  $('sw-search').value=filter[0]
  $('sw-status').onchange=$('sw-search').oninput=()=>{limit=10;target=null;list()}
  paint()
  if(filter[1]&&[...$('sw-status').options].some(x=>x.value===filter[1])){$('sw-status').value=filter[1];list()}
  if(target&&target!==current?.id)toast('Record unavailable. Showing the first match.')
  const rows=$('sw-rows')
  rows.scrollTop=keep?y:0
  const sel=rows.querySelector('[aria-current]')
  if(sel&&!keep)rows.scrollTop=sel.getBoundingClientRect().top-rows.getBoundingClientRect().top
  if(!keep)window.scrollTo(0,0)
  if(polling){
   $('sw-refresh').onclick=poll
   timer=setInterval(poll,10000)
   document.addEventListener('visibilitychange',poll)
   poll()
  }
 }
 return {pages,mount,leave}
})()
@@AGENT_STATUS_FILE@@ forge/repository.css
:root{color-scheme:light;--fg:#1f2328;--dim:#656d76;--subtle:#f6f8fa;--edge:#d1d9e0;--thin:#d1d9e0b3;--link:#0969da;--action:#1f883d;--orange:#fd8c73;--mono:ui-monospace,SFMono-Regular,SF Mono,Menlo,Consolas,Liberation Mono,monospace}
*{box-sizing:border-box}
body{min-width:1200px;margin:0;background:#fff;color:var(--fg);font:14px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif}
a{color:var(--link);text-decoration:none}a:hover{text-decoration:underline}
button,select,input,summary{font:inherit;color:inherit}button,select,summary{cursor:pointer}
button{background:none;border:0;padding:0}
input,select{min-height:32px;max-width:100%;background:white;padding:5px 12px;border:1px solid var(--edge);border-radius:6px;box-shadow:inset 0 1px 0 #1f23280a}
input:focus,select:focus,:focus-visible{outline:2px solid var(--link);outline-offset:-1px}main:focus{outline:none}
h1,h2,h3,h4,p{margin:0}h1,h2,h3,b,strong{font-weight:600}h1{font-size:24px;line-height:1.25}h2{font-size:16px}h3{font-size:14px}
hr{border:none;border-top:1px solid var(--thin);margin:12px 0}
kbd,pre,code{font-family:var(--mono);font-size:12px}
kbd{border:1px solid var(--edge);border-radius:4px;padding:0 4px;line-height:17px}
svg{display:inline-block;vertical-align:text-bottom;flex-shrink:0}
.skip{position:fixed;top:-100px}.skip:focus{top:8px;left:8px;z-index:20;background:white;padding:8px}
.clip{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.grow{flex:1;min-width:0;overflow-wrap:anywhere}.spacer{flex:auto}
.flex,.btn,.iconBtn,.headerSearch,.boxTop,.tab,.entry a,.row,.prTabs a,.topics,.asideLinks a,.agentList,.repoTitle,.command,.readmeBar,.itemLink{display:flex;align-items:center;gap:8px}
.flex{flex-wrap:wrap}
small,.muted,time{color:var(--dim)}small{font-size:12px}.blue{color:var(--link)}
.btn,.iconBtn,.headerSearch{position:relative;min-width:32px;min-height:32px;justify-content:center;font-weight:500;line-height:20px;color:var(--fg);padding:5px 12px;background:var(--subtle);border:1px solid #1f232826;border-radius:6px;box-shadow:0 1px 0 #1f232809;white-space:nowrap}
.iconBtn{color:var(--dim);padding:7px;background:transparent;border-color:var(--edge);box-shadow:none}
.iconBtn.bare{border-color:transparent;min-height:28px;min-width:28px;padding:5px}
.btn:hover,.iconBtn:hover,.headerSearch:hover{background:#eff2f5;text-decoration:none}
.btn:active,.iconBtn:active{background:#e6eaef}
header{background:var(--subtle);border-bottom:1px solid var(--edge)}
.topbar,.crumbs,#tabs{display:flex;align-items:center;gap:12px}
.topbar{height:64px;padding:16px}
.topbar a,#tabs a,.drawerNav a,.prTabs a,.subject a,.filename,.row,.row a,.commitLink,.repoName,.about h2 a{color:var(--fg)}
.mark,#openProfile{display:flex}
.avatar{border-radius:50%;box-shadow:0 0 0 1px #1f232821}
.crumbs{gap:9px}.crumbs span,.crumbs svg,.divider{color:var(--dim)}.crumbs svg{margin-left:-4px}
.headerSearch{width:350px;color:var(--dim);font-size:14px;font-weight:400;justify-content:flex-start;background:transparent;border-color:var(--edge);box-shadow:none;padding:5px 8px}
.divider{height:20px;width:1px;background:var(--edge)}
.navrow{display:flex;align-items:center;gap:4px}
#tabs{min-height:40px;flex:1;flex-wrap:wrap;gap:8px;padding:4px 16px}
.prTabs::-webkit-scrollbar{display:none}
.tab,.prTabs a{flex:none;position:relative;border-radius:6px;padding:0 8px;height:32px;white-space:nowrap}
.tab svg,.prTabs a svg,.filename svg,.btn svg,.topbar .iconBtn,.boxTop>svg,.itemLink svg,.commitLink svg{color:var(--dim)}
.tab:hover,.prTabs a:hover,.itemLink:hover,#hits a:hover,.drawerNav a:hover{background:#818b981a;text-decoration:none}
#tabs [aria-current]{font-weight:600}
#tabs [aria-current]:after,.readmeBar b:after{content:'';position:absolute;left:0;bottom:-4px;height:2px;background:var(--orange);width:100%;border-radius:4px}
.count{background:#818b981f;color:var(--fg);font-size:12px;border-radius:20px;padding:0 6px;line-height:20px;display:inline-block;min-width:20px;text-align:center;font-weight:500}
.wrap{max-width:1280px;margin:0 auto;padding:0 32px}
main{display:flow-root;min-height:66vh}
.repoTitle{padding:16px 0;min-height:65px;border-bottom:1px solid var(--thin)}
.repoName{font-size:20px;font-weight:600}
.pill{display:inline-block;font-size:12px;font-weight:500;line-height:18px;white-space:nowrap;padding:0 7px;color:var(--dim);border:1px solid var(--edge);border-radius:20px;vertical-align:middle}
.repoGrid{display:grid;grid-template-columns:minmax(0,1fr) 296px;gap:24px;margin-top:24px}
.repoGrid>*,.fileView>*{min-width:0}
.directory,.fileView,.pullSearch,.prTitle{margin-top:24px}
.toolbar{margin-bottom:16px;gap:16px;min-height:32px}
.toolbar .btn{max-width:100%}.toolbar .btn b{font-weight:500}
.branchInfo{display:flex;align-items:center;gap:5px;white-space:nowrap}.branchInfo b{color:var(--fg);font-weight:500}
.goFile{background:white;color:var(--dim);border-color:var(--edge);width:205px;justify-content:flex-start;padding:5px 8px;font-weight:400;box-shadow:inset 0 1px 0 #1f232805}
.goFile kbd{margin-left:auto}
.menu{position:relative}.menu summary{list-style:none;display:flex}.menu summary::-webkit-details-marker{display:none}
.greenMenu summary.btn{color:white;background:var(--action);border-color:#1f232826;font-weight:600}
.greenMenu summary svg{color:inherit}.greenMenu summary:hover{background:#1c8139}
.pop,dialog{border:1px solid var(--edge);border-radius:12px;box-shadow:0 8px 24px #140e2117,0 2px 8px #140e2112;background:white;color:var(--fg)}
.pop{position:absolute;left:0;top:calc(100% + 5px);width:min(348px,100vw - 32px);z-index:8;padding:8px;font-size:14px}
.menu.end .pop{left:auto;right:0}
.pop>a,.pop>b,.pop>p,.command{display:flex;gap:8px;align-items:center;color:var(--fg);padding:8px;border-radius:6px;}
.pop>a:hover{background:var(--subtle);text-decoration:none}.pop>p{color:var(--dim);font-size:12px}
.command{margin:4px 8px;border:1px solid var(--edge);padding:2px 4px 2px 8px;justify-content:space-between}.command code{overflow-wrap:anywhere}
.box{border:1px solid var(--edge);border-radius:6px;background:white;min-width:0;overflow:hidden}
.boxTop{background:var(--subtle);min-height:48px;padding:12px 16px;color:var(--dim);gap:8px;flex-wrap:wrap}
.boxTop b{color:var(--fg)}.boxTop:not(:last-child){border-bottom:1px solid var(--edge)}
.tree .lastCommit{min-height:52px;padding:12px 16px;flex-wrap:nowrap;gap:8px}
.tree b,.commitLink{white-space:nowrap}.commitHash{font:12px var(--mono);color:var(--dim)}
.commitLink{margin-left:8px}.commitLink svg{margin-right:3px}
.entry{height:40px;display:grid;grid-template-columns:minmax(140px,31%) minmax(0,1fr) 126px;align-items:center;gap:12px;padding:0 16px}
.entry+.entry,.row+.row,.boxTop+.row,.boxTop+#change{border-top:1px solid var(--thin)}
.filename svg.folder{color:#54aeff}.entry a{min-width:0}
.subject a,.boxTop .subject a{color:var(--dim);display:inline}
.entry time{text-align:right}.entry:hover,.row:hover{background:var(--subtle)}
.entry a:hover,.commitLink:hover,.subject a:hover,.row a:hover,.about h2 a:hover,a.row:hover b,a.row:hover h2,a.row:hover .title{color:var(--link)}
time{white-space:nowrap}
.about section{padding-bottom:20px;border-bottom:1px solid var(--thin);margin-bottom:20px}
.about section:last-child{border:0}.about h2{margin-bottom:14px}.about h2 .count{margin-left:5px}
.about p{font-size:16px;margin-bottom:16px;overflow-wrap:anywhere}
.topics{gap:4px;flex-wrap:wrap;margin-bottom:16px}.topics a{background:#ddf4ff;color:#0969da;line-height:22px;border-radius:16px;font-size:12px;font-weight:500;padding:0 10px}
.topics a:hover{background:#0969da;color:white;text-decoration:none}
.asideLinks{display:grid;gap:8px}.asideLinks a{color:var(--dim);overflow-wrap:anywhere}.asideLinks a:hover{color:var(--link);text-decoration:none}
.agentList{gap:5px;flex-wrap:wrap}
.langBar{display:flex;gap:2px;border-radius:8px;height:8px;overflow:hidden}
.legend{display:flex;flex-wrap:wrap;gap:4px 16px;color:var(--dim);font-size:12px;margin:9px 0}
.legend i{width:10px;height:10px;border-radius:50%;display:inline-block;margin-right:6px}
.legend b{color:var(--fg)}
#readme{margin-top:16px}.readmeBar{padding:0 16px;height:48px;border-bottom:1px solid var(--edge)}
.readmeBar b{position:relative;height:100%;padding:12px 8px}.readmeBar b:after{bottom:-1px}.readmeBar svg{color:var(--dim);margin-right:6px}
.markdown{padding:32px;font-size:16px}
.markdown h1,.markdown h2{padding-bottom:.3em;border-bottom:1px solid var(--thin);margin-bottom:16px;font-size:2em}
.markdown h2{font-size:1.5em;margin-top:24px}
.markdown pre{background:var(--subtle);padding:16px;overflow:auto;border-radius:6px}
.markdown code{background:var(--subtle);border-radius:6px;padding:3px 6px}

.fileView{display:grid;grid-template-columns:280px minmax(0,1fr);gap:24px}
.fileView aside{border-right:1px solid var(--edge);padding-right:16px;min-width:0}.fileView aside .flex{justify-content:space-between}
.fileView input{width:100%;margin:12px 0}
#filelist{position:relative;overflow:auto;max-height:74vh}
.itemLink{padding:6px;border-radius:6px;color:var(--fg);overflow-wrap:anywhere;line-height:1.3;font-size:13px}
.itemLink.current,.row.selected{background:#ddf4ff}
.filePath{overflow-wrap:anywhere;font-size:16px;font-weight:600;min-width:0}.fileView .filePath{margin-bottom:16px}
.filePath span{padding:0 6px;color:var(--dim);font-weight:400}.directory .filePath{flex:1}
.viewer{font:12px/20px var(--mono);max-height:76vh;overflow:auto;tab-size:4;padding:8px 0}
.line{display:flex;width:max-content;min-width:100%;white-space:pre;padding:0 16px 0 0}
.ln{width:64px;text-align:right;flex:none;color:var(--dim);user-select:none;margin-right:16px;padding-right:10px}
.add{background:#e6ffec}.add .ln{background:#ccffd8}.del{background:#ffebe9}.del .ln{background:#ffd7d5}.hunk{background:#ddf4ff;color:var(--dim)}
.picture{display:block;max-width:100%;margin:auto}
.empty{text-align:center;margin:32px 12px;color:var(--dim)}.empty h2{color:var(--fg);margin:12px}.empty .btn{display:inline-flex;margin-top:16px}
.sectionHeading{justify-content:space-between;margin:24px 0 16px}
.pullSearch{gap:0;flex-wrap:nowrap;margin-bottom:16px}
.pullSearch label{display:flex;align-items:center;gap:6px;border-radius:6px 0 0 6px;background:var(--subtle);padding:5px 12px;height:32px;border:1px solid var(--edge)}
.pullSearch input{height:32px;min-width:0;flex:auto;border-radius:0 6px 6px 0;border-left:0}
.pullSearch .btn{margin-left:12px}
.filters{gap:20px}.filters [aria-pressed=true]{font-weight:600;color:var(--fg)}
.filters button:hover{color:var(--link)}
.row{padding:12px 16px;line-height:1.5;gap:12px;overflow-wrap:anywhere}
a.row:hover{text-decoration:none}.row .muted,.row small{font-size:12px}
.row b,.title{font-size:15px;font-weight:600}.title{font-size:16px;line-height:1.35;margin-bottom:4px}
.prRow{align-items:flex-start;gap:8px}.prIcon{margin-top:3px}
.purple{color:#8250df}.red,.danger{color:#cf222e}.green,.success{color:#1a7f37}.orange{color:#9a6700}
.pill.purple{color:#6e40c9;border-color:#c9abff;background:#fbefff}
.pill.orange{color:#7d4e00;background:#fff8c5;border-color:#eac54f}
.pill.green{color:#116329;background:#dafbe1;border-color:#82d696}
.asideDelta{display:grid;justify-items:end;margin-right:12px;color:var(--dim)}.delta{display:inline-flex;gap:4px;white-space:nowrap;font-size:12px}.delta b{font-size:12px}
.prTitle h1{font-size:30px;font-weight:400;overflow-wrap:anywhere;margin-bottom:10px}.prTitle .flex{color:var(--dim);overflow-wrap:anywhere}
.ref{padding:3px 6px;background:#ddf4ff;color:#0550ae;border-radius:6px}
.prTitle .pill{color:white;background:var(--dim);font-size:14px;padding:5px 12px;border:none}.prTitle .orange{background:#9a6700}.prTitle .purple{background:#8250df}.prTitle .green{background:var(--action)}.prTitle .red{background:#cf222e}
.prTabs{display:flex;align-items:center;margin:20px 0;overflow-x:auto;scrollbar-width:none;border-bottom:1px solid var(--edge)}
.prTabs a{height:42px;padding:8px 14px;border:1px solid transparent;border-radius:6px 6px 0 0}
.prTabs [aria-current]{font-weight:600;border-color:var(--edge);border-bottom-color:transparent}
.conversation{display:flex;gap:16px}.conversation .box{flex:auto}.conversation+.conversation{margin-top:20px}
.note{padding:16px;overflow-wrap:anywhere}.note details{margin-top:12px}.note details summary{font-size:12px;color:var(--dim)}
.note p{margin:8px 0}.timeline{padding:16px;margin-left:74px;border-left:2px solid var(--edge);color:var(--dim)}
.timeline svg{margin-right:6px}.trace{font-size:13px;overflow-wrap:anywhere}.trace h3{margin-bottom:10px}.trace section{margin-bottom:14px;padding-bottom:14px}
.experiment{margin:16px 0 0 56px}
.output{padding:16px;border-radius:6px;background:#0d1117;color:#e6edf3;white-space:pre-wrap;overflow-wrap:anywhere;max-height:540px;overflow:auto}
.fileTools{justify-content:space-between}.fileTools select{min-width:0;flex:auto}.codehead{overflow-wrap:anywhere}
footer{display:flex;align-items:center;justify-content:center;gap:8px 16px;flex-wrap:wrap;color:var(--dim);font-size:12px;margin:56px 0 40px}
footer svg{width:20px;height:20px;opacity:.65}footer a{color:var(--dim)}
dialog{padding:16px;width:min(660px,96vw);max-width:100vw}
dialog::backdrop{background:#1f232859}
#drawer{height:100dvh;max-height:100dvh;width:min(326px,94vw);margin:0;border:0;border-radius:0 12px 12px 0}
#drawer.rightSide{margin-left:auto;border-radius:12px 0 0 12px}
#drawer p{margin-top:16px}.drawerNav{margin-top:16px}.drawerNav h3{margin:12px 8px;color:var(--dim);font-size:12px}
.drawerNav a{color:var(--fg);height:36px}
#finder{margin-top:10vh}#finder input{flex:1;min-width:0}
#hits{margin-top:14px;max-height:58vh;overflow:auto}
#hits a{display:flex;align-items:center;gap:10px;color:var(--fg);border-radius:6px;padding:8px;overflow-wrap:anywhere}
#toast:not(:empty){position:fixed;left:20px;bottom:20px;background:var(--fg);color:white;border-radius:6px;padding:12px 18px}
@@AGENT_STATUS_FILE@@ forge/discovery.css
.projectLinks{display:flex;gap:16px;margin:-4px 0 16px;font-size:13px;flex-wrap:wrap}
.projectRow .flex{margin-left:auto}
.projectRow .btn:hover,.skillTools a:hover{color:var(--link)}
.skillTools,.skillTools a{display:flex;align-items:center;gap:8px}
.skillTools{margin-bottom:16px;justify-content:space-between;flex-wrap:wrap}
.skillTools a{font-size:14px;color:var(--dim);padding:6px 8px;border-radius:6px}
.skillTools a[aria-current]{background:#818b981a;font-weight:600;color:var(--fg)}
.skillDoc>svg,.dailyPanel small,#dailyList .row>svg{color:var(--dim)}
.skillDoc{align-items:flex-start;padding-block:16px}
.skillDoc>svg{margin-top:3px}
.skillDoc b,#dailyList .row code{color:var(--link)}
.skillDoc p{margin:4px 0 8px}
.skillDoc code{color:var(--dim);margin-top:3px}
.skillDoc .flex{gap:6px}
[data-density]{background:#eff2f5;border-radius:2px;box-shadow:inset 0 0 0 1px #1f23280d}
[data-density="1"]{background:#9be9a8}
[data-density="2"]{background:#40c463}
[data-density="3"]{background:#30a14e}
[data-density="4"]{background:#216e39}
.previewDays{display:grid;grid-template-rows:repeat(7,10px);grid-auto-flow:column;grid-auto-columns:10px;gap:3px;width:max-content;margin-bottom:8px}
.previewDays:hover i{outline:1px solid var(--edge)}
.dailyPanel{padding:16px}
.dailyPanel h2{font-weight:500}
.dailyMap{display:flex;gap:6px;margin:12px 0;font-size:12px}
.daysScroll{overflow-x:auto;direction:rtl;scrollbar-width:thin;padding:3px;flex:1}
.daysOfWeek,.dayGrid{display:grid;grid-template-rows:16px repeat(7,12px);gap:3px;align-items:center}
.daysOfWeek{padding:3px 0}
.daysOfWeek span:nth-child(1){grid-row:2}
.daysOfWeek span:nth-child(2){grid-row:4}
.daysOfWeek span:nth-child(3){grid-row:6}
.dayGrid{direction:ltr;grid-template-columns:repeat(53,minmax(12px,1fr));min-width:792px}
.dayGrid span{white-space:nowrap}
.dayGrid button{width:100%;height:100%;position:relative}
.dayGrid button[aria-pressed=true],.dayGrid button:hover,.dayGrid button:focus-visible{outline:2px solid var(--link);outline-offset:1px}
.dayScale{display:flex;align-items:center;gap:4px}
.dayScale i{width:11px;height:11px}
.dailyHead{margin:24px 0 12px}
.dailyHead button:disabled{opacity:.45;cursor:default}
.dailyHead input{min-width:0}
main[data-view=contributions] .asideLinks{margin-top:12px}
.skillSource .viewer{font-size:14px;line-height:1.65}
.skillSource .line{width:100%;white-space:pre-wrap;overflow-wrap:anywhere}
.skillSource .ln{width:40px;margin-right:8px}
.dayGrid button[data-report-week]:not([aria-pressed=true]){box-shadow:inset 0 0 0 1px #0969daa1}
.dayGrid button[aria-pressed=true]{z-index:1}
.calendarReport{display:flex;align-items:center;justify-content:space-between;gap:12px 20px;flex-wrap:wrap;margin:14px -16px -16px;padding:14px 16px;border-top:1px solid var(--thin);background:var(--subtle)}
.calendarReport .segments button,.calendarReport select{background:#fff}
.calendarReport .segments button{min-width:30px;padding:5px}
.calendarReport .reportDetails .flex{flex-wrap:nowrap;gap:10px}
.calendarReport #reportCoverage{display:block;margin-top:5px}
.calendarReport .reportActions{display:flex;align-items:center;gap:8px;max-width:100%}
.calendarReport select{width:fit-content;max-width:210px;text-overflow:ellipsis}
.calendarReport #weekReport{white-space:nowrap;flex:none}
@@AGENT_STATUS_FILE@@ forge/monitor.css
.mon{--ink:#1f2328;--dim:#656d76;--hair:#d1d9e0;--mist:#f6f8fa;--link:#0969da;--green:#1f883d;color:var(--ink)}
.mon *{min-width:0}
.mon .ic{width:16px;height:16px;flex:none;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.mon h1,.mon h2{margin:0;letter-spacing:normal;line-height:1.5;font-weight:600}
.mon h1{font-size:20px}
.mon h2{font-size:14px}
.mon small,.mon .sub,.mon .leg{color:var(--dim);font-weight:400;font-size:12px;line-height:1.5}
.mon .rowtools,.mon .intro,.mon .dates,.mon .segments,.mon .actions,.mon .meta-row,.mon .leg,.mon .choice,.mon .info,.mon .topic{display:flex;align-items:center;gap:8px}
.mon .rowtools,.mon .meta-row,.mon .info{justify-content:space-between;flex-wrap:wrap}
.mon .lead{gap:12px;margin:24px 0 16px}
.mon .intro{gap:16px}
.mon button,.mon select,.mon .dates span{display:inline-flex;align-items:center;justify-content:center;gap:6px;background:var(--mist);border:1px solid var(--hair);border-radius:6px;min-height:32px;padding:5px 12px;color:var(--ink);font:inherit;font-weight:500;line-height:20px;box-shadow:0 1px 0 #1f23280a;cursor:pointer}
.mon button:hover,.mon select:hover,.mon .dates span:hover{background:#eff2f5}
.mon button:focus-visible,.mon select:focus-visible,.mon .dates span:focus-within,.mon summary:focus-visible,.mon .figure:focus-visible{outline:2px solid var(--link);outline-offset:2px;z-index:1}
.mon button:disabled{opacity:.55;cursor:not-allowed}
.mon .accent{background:var(--green);border-color:#1f232826;color:white}
.mon .accent:hover{background:#1c8139}
.mon select{max-width:260px}
.mon .dates,.mon .segments{gap:0}
.mon .dates button{padding:5px 7px}
.mon .dates span{position:relative;white-space:nowrap;padding:5px 10px}
.mon .dates input{position:absolute;inset:0;opacity:0;cursor:pointer;width:100%;height:100%;min-height:0;padding:0}
.mon .dates input::-webkit-calendar-picker-indicator{width:100%;height:100%;cursor:pointer;margin:0}
.mon .segments button{padding:3px 10px;font-size:12px;min-height:28px}
.mon .dates>:not(:first-child),.mon .segments>:not(:first-child){border-top-left-radius:0;border-bottom-left-radius:0;margin-left:-1px}
.mon .dates>:not(:last-child),.mon .segments>:not(:last-child){border-top-right-radius:0;border-bottom-right-radius:0}
.mon .segmented [aria-pressed=true]{background:white;border-color:#818b98;box-shadow:inset 0 1px 2px #1f23281f;font-weight:600;z-index:1}
.mon .textbutton{border:none;background:none;box-shadow:none;font-size:12px;color:var(--link);min-height:24px;padding:0}
.mon .textbutton:hover{background:none;text-decoration:underline}

.mon .layout{display:grid;grid-template-columns:272px minmax(0,1fr);gap:16px 24px;align-items:start}
.mon .layout>aside{grid-row:1/5;grid-column:1}
.mon .layout>:not(aside){grid-column:2}
.mon .panel{margin:0;border:1px solid var(--hair);border-radius:6px;background:white;box-shadow:none;overflow:hidden}
.mon .chart-head,.mon .evidence .info{padding:12px 16px;background:var(--mist);border-bottom:1px solid var(--hair)}
.mon .topic svg{color:var(--dim)}
.mon .summary{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));padding:16px;border-bottom:1px solid var(--hair)}
.mon .summary>div+div{padding-left:16px;border-left:1px solid var(--hair)}
.mon .value{font-size:22px;font-weight:600;line-height:1.35;display:block;overflow-wrap:anywhere}
.mon .value small{margin-left:4px}
.mon .value .no-data{margin:0}
.mon .up{color:#1a7f37}
.mon .down{color:#cf222e}
.mon .figure{position:relative}
.mon .figure:focus-visible{outline-offset:-2px}
.mon .weekly-chart{display:block;width:100%;height:auto}
.mon .caption{border-top:1px solid var(--hair);font-size:12px;color:var(--dim);padding:12px 16px;overflow-wrap:anywhere}

.mon .side .info{padding:8px 10px}
.mon .catalogue{max-height:480px;overflow:auto;scrollbar-width:thin}
.mon .choice{position:relative;border-radius:6px;gap:4px}
.mon .choice.active{background:#eff2f5}
.mon .choice.active::before{content:"";position:absolute;left:0;width:4px;top:8px;bottom:8px;border-radius:6px;background:var(--link)}
.mon .choice:not(.active):hover{background:var(--mist)}
.mon .choose,.mon .choose:hover{flex:1;text-align:left;border:0;background:none;box-shadow:none;padding:10px 0 10px 12px;justify-content:space-between}
.mon .choose:focus-visible{outline-offset:-2px}
.mon .choose strong,.mon .choose small{display:block;overflow-wrap:anywhere}
.mon .choose strong{font-weight:500}
.mon .active .choose strong{font-weight:600}
.mon .choose small{margin-top:2px}
.mon .spark{width:44px;height:24px;flex:none;color:var(--dim)}
.mon .active .spark{color:var(--link)}
.mon .checkcol{padding:10px;cursor:pointer;display:flex}
.mon .checkcol input{cursor:pointer;min-height:0;accent-color:var(--link);width:16px;height:16px;margin:0;padding:0}
.mon .sidefoot{padding:10px 10px 12px}
.mon .cmd{padding:14px 10px;border-top:1px solid var(--hair)}
.mon .cmd summary{font-weight:500;cursor:pointer}
.mon .cmd summary:hover{color:var(--link)}
.mon .cmd p{margin:8px 0}
.mon .cmd code{overflow-wrap:anywhere;white-space:pre-wrap;display:block;padding:8px;margin:8px 0;background:var(--mist);border-radius:6px;user-select:all}

.mon .heat{padding:16px}
.mon .year-map{padding:12px 2px}
.mon .matrix{display:grid;grid-template-columns:32px repeat(52,minmax(10px,1fr));gap:3px;align-items:center}
.mon .matrix>span{white-space:nowrap;font-size:11px;line-height:1.3}
.mon .matrix .weekday{align-self:stretch;display:flex;align-items:center}
.mon .matrix button,.mon .chip{display:block;min-height:0;width:100%;aspect-ratio:1;background:#eff2f5;border:0;border-radius:2px;box-shadow:inset 0 0 0 1px #1f23280d;padding:0}
.mon .chip{width:11px}
.mon .matrix [data-level="1"],.mon .chip[data-level="1"]{background:#9be9a8}
.mon .matrix [data-level="2"],.mon .chip[data-level="2"]{background:#40c463}
.mon .matrix [data-level="3"],.mon .chip[data-level="3"]{background:#30a14e}
.mon .matrix [data-level="4"],.mon .chip[data-level="4"]{background:#216e39}
.mon .matrix button.is-week{outline:1px solid var(--link);outline-offset:0}
.mon .matrix button:hover,.mon .matrix button:focus-visible{outline:2px solid var(--ink);outline-offset:0}
.mon .leg{gap:4px}
.mon .hover{min-height:18px}

.mon .evidence .info h2 small{margin-left:6px}
.mon .proofs{max-height:440px;overflow:auto}
.mon .proof{display:grid;align-items:start;gap:16px;grid-template-columns:106px minmax(0,1fr) minmax(80px,18%);padding:12px 16px;overflow-wrap:anywhere}
.mon .proof+.proof{border-top:1px solid var(--hair)}
.mon .proof time,.mon .proof code{font-size:12px;color:var(--dim)}
.mon .proof b,.mon .proof strong{font-weight:600}
.mon .proof strong{text-align:right}
.mon .proof p{margin:2px 0;color:var(--dim)}
.mon .empty{padding:24px;text-align:center;color:var(--dim)}
.mon .spaced{margin-top:0}
.mon .statusmsg{position:fixed;bottom:24px;left:50%;transform:translateX(-50%);padding:8px 16px;border-radius:6px;color:white;background:var(--ink);z-index:8}
.mon .statusmsg:empty{display:none}
.mon dialog{max-width:95vw;width:1020px;border:1px solid var(--hair);padding:0;border-radius:6px;max-height:93dvh;color:var(--ink);box-shadow:0 8px 32px #1f232833}
.mon dialog::backdrop{background:#1f232866}
.mon .reportbar{padding:12px 16px;border-bottom:1px solid var(--hair)}
.mon iframe{width:100%;display:block;height:72dvh;border:none}
@@AGENT_STATUS_FILE@@ forge/swarm.css
.sw-console{overflow-wrap:anywhere}
.sw-console .sectionHeading{gap:12px}
.sw-console .boxTop h2,.sw-console .boxTop b{color:var(--fg)}
.sw-console .boxTop{border-bottom:1px solid var(--thin)}
.sw-console select{font-weight:500}
.sw-console .pill.red{color:#a40e26;border-color:#ff8182;background:#ffebe9}
#sw-stamp{font-size:12px;margin-right:4px;color:var(--dim);font-variant-numeric:tabular-nums}
.sw-dot{display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:6px;background:#818b98}
.sw-dot.on{background:var(--action)}.sw-dot.late{background:#bf8700}
.sw-stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));margin-bottom:16px}
.sw-stats>*{padding:14px 18px;display:grid;align-items:center;grid-template-columns:auto 1fr auto;gap:8px;color:var(--dim);border-left:1px solid var(--thin)}
.sw-stats>*:first-child{border-left:none}
.sw-stats strong{font-size:21px;line-height:1.3;color:var(--fg);font-variant-numeric:tabular-nums}
.sw-guide{border-color:#a1c6f5;margin-bottom:20px}
.sw-lead{padding:16px;display:flex;gap:12px;align-items:flex-start;background:#f1f8ff}
.sw-lead>svg{color:#0550ae}
.sw-guide h2{font-size:18px;margin:6px 0 2px;line-height:1.35}
.sw-guide p,.sw-meta,.sw-note,.sw-bottom{color:var(--dim)}
.sw-action.btn{background:var(--action);color:white;border-color:#1f23282b;font-weight:600}
.sw-action.btn:hover{background:#1a7f37;color:white}
.sw-action.btn svg{color:inherit}
.sw-basis{display:flex;align-items:baseline;gap:6px 10px;flex-wrap:wrap;padding:12px 16px;border-top:1px solid #c6dcf7}
.sw-basis a{font-weight:600}
.sw-basis>span:last-child{flex:1 1 420px}
.sw-alerts{padding:0 0 16px}.sw-alerts div{padding:6px 0}
.sw-note{display:flex;align-items:center;flex-wrap:wrap;justify-content:space-between;gap:6px;margin:0 0 16px}
.sw-split{display:grid;grid-template-columns:minmax(292px,32%) minmax(0,1fr);gap:20px;align-items:start}
.sw-browser .boxTop{padding:10px 14px 12px}
.sw-browser label{position:relative;width:100%}
.sw-browser label svg{position:absolute;left:10px;top:9px}
#sw-search{width:100%;padding-left:32px}
#sw-rows{max-height:610px;overflow-y:auto;scrollbar-width:thin;overscroll-behavior:contain}
.sw-row{display:block;padding:12px 16px;color:var(--fg);line-height:1.4}
.sw-row+.sw-row,#sw-more{border-top:1px solid var(--thin)}
.sw-row:hover{background:var(--subtle);text-decoration:none}
.sw-row .flex{justify-content:space-between}
.sw-row b{display:block;margin:4px 0}
.sw-row:hover b{color:var(--link)}
.sw-row[aria-current]{background:#ddf4ff;box-shadow:inset 3px 0 var(--link)}
#sw-more{width:100%;color:var(--link);font-weight:500;padding:12px}
#sw-detail{scroll-margin-top:10px}
#sw-detail .boxTop{padding:13px 18px}
#sw-detail .boxTop h2{font-size:18px;line-height:1.35;margin-top:2px}
.sw-empty{display:grid;justify-items:center;gap:12px;padding:28px}
.sw-body{padding:16px 18px}
.sw-summary{margin:12px 0 18px;font-size:15px}
.sw-meta,.sw-body li{font-size:13px}
.sw-body ul{padding-left:20px;margin:6px 0 18px}
.sw-body li{margin:4px 0}
.sw-stage{position:relative;margin:16px 0;padding-left:26px}
.sw-stage h3{margin-bottom:8px}
.sw-stage h3 svg{color:var(--dim);position:absolute;left:0;top:2px}
.sw-stage:after{content:"";position:absolute;top:24px;bottom:-8px;left:7px;border-left:2px solid var(--edge)}
.sw-job{display:flex;align-items:center;gap:10px;padding:8px 12px;border:1px solid var(--edge);border-radius:6px;margin:6px 0}
.sw-job .grow>span,.sw-job small{color:var(--dim);font-size:12px}
.sw-job small{text-align:right;font-variant-numeric:tabular-nums}
.sw-result{background:var(--subtle);padding:12px 14px;border-radius:6px}
.sw-result p{margin-top:6px}.sw-result b{margin-right:6px}
.sw-links,.sw-skills{gap:8px 18px;margin:12px 0}
.sw-links a{font-weight:500;display:inline-flex;align-items:center;gap:4px;min-height:28px}
.sw-source{display:flex;align-items:center;gap:8px;color:var(--dim);font-size:12px;border-top:1px solid var(--thin);padding-top:6px;margin-top:6px}
.sw-source code{min-width:0;flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.sw-source strong{color:var(--fg)}
.sw-metrics{width:100%;border-spacing:0;table-layout:fixed;margin:14px 0 8px;line-height:1.4;font-variant-numeric:tabular-nums;font-size:13px}
.sw-metrics th,.sw-metrics td{padding:9px 8px;text-align:right;vertical-align:middle;border-bottom:1px solid var(--thin)}
.sw-metrics th{font-weight:500}
.sw-metrics th:first-child{text-align:left;width:33%}
.sw-metrics thead th{font-weight:600;background:var(--subtle)}
.sw-metrics th:last-child{width:16%}
.sw-metrics th small{display:block}
.sw-rail{margin-top:3px;height:4px;background:#eaeef2;border-radius:3px;overflow:hidden}
.sw-rail i{display:block;height:100%;border-radius:3px}
.sw-rail .first,.sw-metrics th:nth-child(2) i{background:#0969da}
.sw-rail .second,.sw-metrics th:nth-child(3) i{background:#8250df}
.sw-metrics th i{display:inline-block;margin-right:5px;width:8px;height:8px;border-radius:50%}
.sw-bottom{margin:18px 0;font-size:12px;text-align:right}
#sw-dialog{max-width:96vw;max-height:92dvh;overflow:auto}
#sw-dialog p{margin:12px 0;color:var(--dim)}
#sw-dialog label{display:block;margin:10px 0 4px;font-weight:600}
#sw-dialog textarea{width:100%;border:1px solid var(--edge);padding:8px 10px;border-radius:6px;resize:vertical;font:inherit;color:inherit;background:var(--subtle)}
.sw-day{display:flex;align-items:center;flex-wrap:wrap;gap:4px 8px;margin:-3px 0 16px;color:var(--dim);font-size:13px}
.sw-day b{color:var(--fg)}
.sw-day a:last-child{margin-left:auto}
@@AGENT_STATUS_FILE@@ forge/OCTICONS-LICENSE.txt
@primer/octicons 19.44.0 · https://github.com/primer/octicons
MIT License

Copyright (c) 2026 GitHub Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
@@AGENT_STATUS_FILE@@ forge/octicons.json
{
  "three-bars": "<path d=\"M1 2.75A.75.75 0 0 1 1.75 2h12.5a.75.75 0 0 1 0 1.5H1.75A.75.75 0 0 1 1 2.75Zm0 5A.75.75 0 0 1 1.75 7h12.5a.75.75 0 0 1 0 1.5H1.75A.75.75 0 0 1 1 7.75ZM1.75 12h12.5a.75.75 0 0 1 0 1.5H1.75a.75.75 0 0 1 0-1.5Z\"/>",
  "repo": "<path d=\"M2 2.5A2.5 2.5 0 0 1 4.5 0h8.75a.75.75 0 0 1 .75.75v12.5a.75.75 0 0 1-.75.75h-2.5a.75.75 0 0 1 0-1.5h1.75v-2h-8a1 1 0 0 0-.714 1.7.75.75 0 1 1-1.072 1.05A2.495 2.495 0 0 1 2 11.5Zm10.5-1h-8a1 1 0 0 0-1 1v6.708A2.486 2.486 0 0 1 4.5 9h8ZM5 12.25a.25.25 0 0 1 .25-.25h3.5a.25.25 0 0 1 .25.25v3.25a.25.25 0 0 1-.4.2l-1.45-1.087a.249.249 0 0 0-.3 0L5.4 15.7a.25.25 0 0 1-.4-.2Z\"/>",
  "lock": "<path d=\"M4 4a4 4 0 0 1 8 0v2h.25c.966 0 1.75.784 1.75 1.75v5.5A1.75 1.75 0 0 1 12.25 15h-8.5A1.75 1.75 0 0 1 2 13.25v-5.5C2 6.784 2.784 6 3.75 6H4Zm8.25 3.5h-8.5a.25.25 0 0 0-.25.25v5.5c0 .138.112.25.25.25h8.5a.25.25 0 0 0 .25-.25v-5.5a.25.25 0 0 0-.25-.25ZM10.5 6V4a2.5 2.5 0 1 0-5 0v2Z\"/>",
  "search": "<path d=\"M10.68 11.74a6 6 0 0 1-7.922-8.982 6 6 0 0 1 8.982 7.922l3.04 3.04a.749.749 0 0 1-.326 1.275.749.749 0 0 1-.734-.215ZM11.5 7a4.499 4.499 0 1 0-8.997 0A4.499 4.499 0 0 0 11.5 7Z\"/>",
  "git-pull-request": "<path d=\"M1.5 3.25a2.25 2.25 0 1 1 3 2.122v5.256a2.251 2.251 0 1 1-1.5 0V5.372A2.25 2.25 0 0 1 1.5 3.25Zm5.677-.177L9.573.677A.25.25 0 0 1 10 .854V2.5h1A2.5 2.5 0 0 1 13.5 5v5.628a2.251 2.251 0 1 1-1.5 0V5a1 1 0 0 0-1-1h-1v1.646a.25.25 0 0 1-.427.177L7.177 3.427a.25.25 0 0 1 0-.354ZM3.75 2.5a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Zm0 9.5a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Zm8.25.75a.75.75 0 1 0 1.5 0 .75.75 0 0 0-1.5 0Z\"/>",
  "git-merge": "<path d=\"M5.45 5.154A4.25 4.25 0 0 0 9.25 7.5h1.378a2.251 2.251 0 1 1 0 1.5H9.25A5.734 5.734 0 0 1 5 7.123v3.505a2.25 2.25 0 1 1-1.5 0V5.372a2.25 2.25 0 1 1 1.95-.218ZM4.25 13.5a.75.75 0 1 0 0-1.5.75.75 0 0 0 0 1.5Zm8.5-4.5a.75.75 0 1 0 0-1.5.75.75 0 0 0 0 1.5ZM5 3.25a.75.75 0 1 0 0 .005V3.25Z\"/>",
  "git-pull-request-closed": "<path d=\"M3.25 1A2.25 2.25 0 0 1 4 5.372v5.256a2.251 2.251 0 1 1-1.5 0V5.372A2.251 2.251 0 0 1 3.25 1Zm9.5 5.5a.75.75 0 0 1 .75.75v3.378a2.251 2.251 0 1 1-1.5 0V7.25a.75.75 0 0 1 .75-.75Zm-2.03-5.273a.75.75 0 0 1 1.06 0l.97.97.97-.97a.748.748 0 0 1 1.265.332.75.75 0 0 1-.205.729l-.97.97.97.97a.751.751 0 0 1-.018 1.042.751.751 0 0 1-1.042.018l-.97-.97-.97.97a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734l.97-.97-.97-.97a.75.75 0 0 1 0-1.06ZM2.5 3.25a.75.75 0 1 0 1.5 0 .75.75 0 0 0-1.5 0ZM3.25 12a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Zm9.5 0a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Z\"/>",
  "git-branch": "<path d=\"M9.5 3.25a2.25 2.25 0 1 1 3 2.122V6A2.5 2.5 0 0 1 10 8.5H6a1 1 0 0 0-1 1v1.128a2.251 2.251 0 1 1-1.5 0V5.372a2.25 2.25 0 1 1 1.5 0v1.836A2.493 2.493 0 0 1 6 7h4a1 1 0 0 0 1-1v-.628A2.25 2.25 0 0 1 9.5 3.25Zm-6 0a.75.75 0 1 0 1.5 0 .75.75 0 0 0-1.5 0Zm8.25-.75a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5ZM4.25 12a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Z\"/>",
  "git-commit": "<path d=\"M11.93 8.5a4.002 4.002 0 0 1-7.86 0H.75a.75.75 0 0 1 0-1.5h3.32a4.002 4.002 0 0 1 7.86 0h3.32a.75.75 0 0 1 0 1.5Zm-1.43-.75a2.5 2.5 0 1 0-5 0 2.5 2.5 0 0 0 5 0Z\"/>",
  "code": "<path d=\"m11.28 3.22 4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734L13.94 8l-3.72-3.72a.749.749 0 0 1 .326-1.275.749.749 0 0 1 .734.215Zm-6.56 0a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042L2.06 8l3.72 3.72a.749.749 0 0 1-.326 1.275.749.749 0 0 1-.734-.215L.47 8.53a.75.75 0 0 1 0-1.06Z\"/>",
  "play": "<path d=\"M8 0a8 8 0 1 1 0 16A8 8 0 0 1 8 0ZM1.5 8a6.5 6.5 0 1 0 13 0 6.5 6.5 0 0 0-13 0Zm4.879-2.773 4.264 2.559a.25.25 0 0 1 0 .428l-4.264 2.559A.25.25 0 0 1 6 10.559V5.442a.25.25 0 0 1 .379-.215Z\"/>",
  "project": "<path d=\"M1.75 0h12.5C15.216 0 16 .784 16 1.75v12.5A1.75 1.75 0 0 1 14.25 16H1.75A1.75 1.75 0 0 1 0 14.25V1.75C0 .784.784 0 1.75 0ZM1.5 1.75v12.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25V1.75a.25.25 0 0 0-.25-.25H1.75a.25.25 0 0 0-.25.25ZM11.75 3a.75.75 0 0 1 .75.75v7.5a.75.75 0 0 1-1.5 0v-7.5a.75.75 0 0 1 .75-.75Zm-8.25.75a.75.75 0 0 1 1.5 0v5.5a.75.75 0 0 1-1.5 0ZM8 3a.75.75 0 0 1 .75.75v3.5a.75.75 0 0 1-1.5 0v-3.5A.75.75 0 0 1 8 3Z\"/>",
  "graph": "<path d=\"M1.5 1.75V13.5h13.75a.75.75 0 0 1 0 1.5H.75a.75.75 0 0 1-.75-.75V1.75a.75.75 0 0 1 1.5 0Zm14.28 2.53-5.25 5.25a.75.75 0 0 1-1.06 0L7 7.06 4.28 9.78a.751.751 0 0 1-1.042-.018.751.751 0 0 1-.018-1.042l3.25-3.25a.75.75 0 0 1 1.06 0L10 7.94l4.72-4.72a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042Z\"/>",
  "history": "<path d=\"m.427 1.927 1.215 1.215a8.002 8.002 0 1 1-1.6 5.685.75.75 0 1 1 1.493-.154 6.5 6.5 0 1 0 1.18-4.458l1.358 1.358A.25.25 0 0 1 3.896 6H.25A.25.25 0 0 1 0 5.75V2.104a.25.25 0 0 1 .427-.177ZM7.75 4a.75.75 0 0 1 .75.75v2.992l2.028.812a.75.75 0 0 1-.557 1.392l-2.5-1A.751.751 0 0 1 7 8.25v-3.5A.75.75 0 0 1 7.75 4Z\"/>",
  "book": "<path d=\"M0 1.75A.75.75 0 0 1 .75 1h4.253c1.227 0 2.317.59 3 1.501A3.743 3.743 0 0 1 11.006 1h4.245a.75.75 0 0 1 .75.75v10.5a.75.75 0 0 1-.75.75h-4.507a2.25 2.25 0 0 0-1.591.659l-.622.621a.75.75 0 0 1-1.06 0l-.622-.621A2.25 2.25 0 0 0 5.258 13H.75a.75.75 0 0 1-.75-.75Zm7.251 10.324.004-5.073-.002-2.253A2.25 2.25 0 0 0 5.003 2.5H1.5v9h3.757a3.75 3.75 0 0 1 1.994.574ZM8.755 4.75l-.004 7.322a3.752 3.752 0 0 1 1.992-.572H14.5v-9h-3.495a2.25 2.25 0 0 0-2.25 2.25Z\"/>",
  "clock": "<path d=\"M8 0a8 8 0 1 1 0 16A8 8 0 0 1 8 0ZM1.5 8a6.5 6.5 0 1 0 13 0 6.5 6.5 0 0 0-13 0Zm7-3.25v2.992l2.028.812a.75.75 0 0 1-.557 1.392l-2.5-1A.751.751 0 0 1 7 8.25v-3.5a.75.75 0 0 1 1.5 0Z\"/>",
  "people": "<path d=\"M2 5.5a3.5 3.5 0 1 1 5.898 2.549 5.508 5.508 0 0 1 3.034 4.084.75.75 0 1 1-1.482.235 4 4 0 0 0-7.9 0 .75.75 0 0 1-1.482-.236A5.507 5.507 0 0 1 3.102 8.05 3.493 3.493 0 0 1 2 5.5ZM11 4a3.001 3.001 0 0 1 2.22 5.018 5.01 5.01 0 0 1 2.56 3.012.749.749 0 0 1-.885.954.752.752 0 0 1-.549-.514 3.507 3.507 0 0 0-2.522-2.372.75.75 0 0 1-.574-.73v-.352a.75.75 0 0 1 .416-.672A1.5 1.5 0 0 0 11 5.5.75.75 0 0 1 11 4Zm-5.5-.5a2 2 0 1 0-.001 3.999A2 2 0 0 0 5.5 3.5Z\"/>",
  "file-directory-fill": "<path d=\"M1.75 1A1.75 1.75 0 0 0 0 2.75v10.5C0 14.216.784 15 1.75 15h12.5A1.75 1.75 0 0 0 16 13.25v-8.5A1.75 1.75 0 0 0 14.25 3H7.5a.25.25 0 0 1-.2-.1l-.9-1.2C6.07 1.26 5.55 1 5 1H1.75Z\"/>",
  "file": "<path d=\"M2 1.75C2 .784 2.784 0 3.75 0h6.586c.464 0 .909.184 1.237.513l2.914 2.914c.329.328.513.773.513 1.237v9.586A1.75 1.75 0 0 1 13.25 16h-9.5A1.75 1.75 0 0 1 2 14.25Zm1.75-.25a.25.25 0 0 0-.25.25v12.5c0 .138.112.25.25.25h9.5a.25.25 0 0 0 .25-.25V6h-2.75A1.75 1.75 0 0 1 9 4.25V1.5Zm6.75.062V4.25c0 .138.112.25.25.25h2.688l-.011-.013-2.914-2.914-.013-.011Z\"/>",
  "file-code": "<path d=\"M4 1.75C4 .784 4.784 0 5.75 0h5.586c.464 0 .909.184 1.237.513l2.914 2.914c.329.328.513.773.513 1.237v8.586A1.75 1.75 0 0 1 14.25 15h-9a.75.75 0 0 1 0-1.5h9a.25.25 0 0 0 .25-.25V6h-2.75A1.75 1.75 0 0 1 10 4.25V1.5H5.75a.25.25 0 0 0-.25.25v2.5a.75.75 0 0 1-1.5 0Zm1.72 4.97a.75.75 0 0 1 1.06 0l2 2a.75.75 0 0 1 0 1.06l-2 2a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734l1.47-1.47-1.47-1.47a.75.75 0 0 1 0-1.06ZM3.28 7.78 1.81 9.25l1.47 1.47a.751.751 0 0 1-.018 1.042.751.751 0 0 1-1.042.018l-2-2a.75.75 0 0 1 0-1.06l2-2a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042Zm8.22-6.218V4.25c0 .138.112.25.25.25h2.688l-.011-.013-2.914-2.914-.013-.011Z\"/>",
  "file-media": "<path d=\"M16 13.25A1.75 1.75 0 0 1 14.25 15H1.75A1.75 1.75 0 0 1 0 13.25V2.75C0 1.784.784 1 1.75 1h12.5c.966 0 1.75.784 1.75 1.75ZM1.75 2.5a.25.25 0 0 0-.25.25v10.5c0 .138.112.25.25.25h.94l.03-.03 6.077-6.078a1.75 1.75 0 0 1 2.412-.06L14.5 10.31V2.75a.25.25 0 0 0-.25-.25Zm12.5 11a.25.25 0 0 0 .25-.25v-.917l-4.298-3.889a.25.25 0 0 0-.344.009L4.81 13.5ZM7 6a2 2 0 1 1-3.999.001A2 2 0 0 1 7 6ZM5.5 6a.5.5 0 1 0-1 0 .5.5 0 0 0 1 0Z\"/>",
  "table": "<path d=\"M0 1.75C0 .784.784 0 1.75 0h12.5C15.216 0 16 .784 16 1.75v12.5A1.75 1.75 0 0 1 14.25 16H1.75A1.75 1.75 0 0 1 0 14.25ZM6.5 6.5v8h7.75a.25.25 0 0 0 .25-.25V6.5Zm8-1.5V1.75a.25.25 0 0 0-.25-.25H6.5V5Zm-13 1.5v7.75c0 .138.112.25.25.25H5v-8ZM5 5V1.5H1.75a.25.25 0 0 0-.25.25V5Z\"/>",
  "list-unordered": "<path d=\"M5.75 2.5h8.5a.75.75 0 0 1 0 1.5h-8.5a.75.75 0 0 1 0-1.5Zm0 5h8.5a.75.75 0 0 1 0 1.5h-8.5a.75.75 0 0 1 0-1.5Zm0 5h8.5a.75.75 0 0 1 0 1.5h-8.5a.75.75 0 0 1 0-1.5ZM2 14a1 1 0 1 1 0-2 1 1 0 0 1 0 2Zm1-6a1 1 0 1 1-2 0 1 1 0 0 1 2 0ZM2 4a1 1 0 1 1 0-2 1 1 0 0 1 0 2Z\"/>",
  "mark-github": "<path d=\"M6.766 11.328c-2.063-.25-3.516-1.734-3.516-3.656 0-.781.281-1.625.75-2.188-.203-.515-.172-1.609.063-2.062.625-.078 1.468.25 1.968.703.594-.187 1.219-.281 1.985-.281.765 0 1.39.094 1.953.265.484-.437 1.344-.765 1.969-.687.218.422.25 1.515.046 2.047.5.593.766 1.39.766 2.203 0 1.922-1.453 3.375-3.547 3.64.531.344.89 1.094.89 1.954v1.625c0 .468.391.734.86.547C13.781 14.359 16 11.53 16 8.03 16 3.61 12.406 0 7.984 0 3.563 0 0 3.61 0 8.031a7.88 7.88 0 0 0 5.172 7.422c.422.156.828-.125.828-.547v-1.25c-.219.094-.5.156-.75.156-1.031 0-1.64-.562-2.078-1.609-.172-.422-.36-.672-.719-.719-.187-.015-.25-.093-.25-.187 0-.188.313-.328.625-.328.453 0 .844.281 1.25.86.313.452.64.655 1.031.655s.641-.14 1-.5c.266-.265.47-.5.657-.656\"/>",
  "tag": "<path d=\"M1 7.775V2.75C1 1.784 1.784 1 2.75 1h5.025c.464 0 .91.184 1.238.513l6.25 6.25a1.75 1.75 0 0 1 0 2.474l-5.026 5.026a1.75 1.75 0 0 1-2.474 0l-6.25-6.25A1.752 1.752 0 0 1 1 7.775Zm1.5 0c0 .066.026.13.073.177l6.25 6.25a.25.25 0 0 0 .354 0l5.025-5.025a.25.25 0 0 0 0-.354l-6.25-6.25a.25.25 0 0 0-.177-.073H2.75a.25.25 0 0 0-.25.25ZM6 5a1 1 0 1 1 0 2 1 1 0 0 1 0-2Z\"/>",
  "star": "<path d=\"M8 .25a.75.75 0 0 1 .673.418l1.882 3.815 4.21.612a.75.75 0 0 1 .416 1.279l-3.046 2.97.719 4.192a.751.751 0 0 1-1.088.791L8 12.347l-3.766 1.98a.75.75 0 0 1-1.088-.79l.72-4.194L.818 6.374a.75.75 0 0 1 .416-1.28l4.21-.611L7.327.668A.75.75 0 0 1 8 .25Zm0 2.445L6.615 5.5a.75.75 0 0 1-.564.41l-3.097.45 2.24 2.184a.75.75 0 0 1 .216.664l-.528 3.084 2.769-1.456a.75.75 0 0 1 .698 0l2.77 1.456-.53-3.084a.75.75 0 0 1 .216-.664l2.24-2.183-3.096-.45a.75.75 0 0 1-.564-.41L8 2.694Z\"/>",
  "star-fill": "<path d=\"M8 .25a.75.75 0 0 1 .673.418l1.882 3.815 4.21.612a.75.75 0 0 1 .416 1.279l-3.046 2.97.719 4.192a.751.751 0 0 1-1.088.791L8 12.347l-3.766 1.98a.75.75 0 0 1-1.088-.79l.72-4.194L.818 6.374a.75.75 0 0 1 .416-1.28l4.21-.611L7.327.668A.75.75 0 0 1 8 .25Z\"/>",
  "eye": "<path d=\"M8 2c1.981 0 3.671.992 4.933 2.078 1.27 1.091 2.187 2.345 2.637 3.023a1.62 1.62 0 0 1 0 1.798c-.45.678-1.367 1.932-2.637 3.023C11.67 13.008 9.981 14 8 14c-1.981 0-3.671-.992-4.933-2.078C1.797 10.83.88 9.576.43 8.898a1.62 1.62 0 0 1 0-1.798c.45-.677 1.367-1.931 2.637-3.022C4.33 2.992 6.019 2 8 2ZM1.679 7.932a.12.12 0 0 0 0 .136c.411.622 1.241 1.75 2.366 2.717C5.176 11.758 6.527 12.5 8 12.5c1.473 0 2.825-.742 3.955-1.715 1.124-.967 1.954-2.096 2.366-2.717a.12.12 0 0 0 0-.136c-.412-.621-1.242-1.75-2.366-2.717C10.824 4.242 9.473 3.5 8 3.5c-1.473 0-2.825.742-3.955 1.715-1.124.967-1.954 2.096-2.366 2.717ZM8 10a2 2 0 1 1-.001-3.999A2 2 0 0 1 8 10Z\"/>",
  "copy": "<path d=\"M0 6.75C0 5.784.784 5 1.75 5h1.5a.75.75 0 0 1 0 1.5h-1.5a.25.25 0 0 0-.25.25v7.5c0 .138.112.25.25.25h7.5a.25.25 0 0 0 .25-.25v-1.5a.75.75 0 0 1 1.5 0v1.5A1.75 1.75 0 0 1 9.25 16h-7.5A1.75 1.75 0 0 1 0 14.25Z\"/><path d=\"M5 1.75C5 .784 5.784 0 6.75 0h7.5C15.216 0 16 .784 16 1.75v7.5A1.75 1.75 0 0 1 14.25 11h-7.5A1.75 1.75 0 0 1 5 9.25Zm1.75-.25a.25.25 0 0 0-.25.25v7.5c0 .138.112.25.25.25h7.5a.25.25 0 0 0 .25-.25v-7.5a.25.25 0 0 0-.25-.25Z\"/>",
  "check": "<path d=\"M13.78 4.22a.75.75 0 0 1 0 1.06l-7.25 7.25a.75.75 0 0 1-1.06 0L2.22 9.28a.751.751 0 0 1 .018-1.042.751.751 0 0 1 1.042-.018L6 10.94l6.72-6.72a.75.75 0 0 1 1.06 0Z\"/>",
  "check-circle": "<path d=\"M0 8a8 8 0 1 1 16 0A8 8 0 0 1 0 8Zm1.5 0a6.5 6.5 0 1 0 13 0 6.5 6.5 0 0 0-13 0Zm10.28-1.72-4.5 4.5a.75.75 0 0 1-1.06 0l-2-2a.751.751 0 0 1 .018-1.042.751.751 0 0 1 1.042-.018l1.47 1.47 3.97-3.97a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042Z\"/>",
  "check-circle-fill": "<path d=\"M8 16A8 8 0 1 1 8 0a8 8 0 0 1 0 16Zm3.78-9.72a.751.751 0 0 0-.018-1.042.751.751 0 0 0-1.042-.018L6.75 9.19 5.28 7.72a.751.751 0 0 0-1.042.018.751.751 0 0 0-.018 1.042l2 2a.75.75 0 0 0 1.06 0Z\"/>",
  "x": "<path d=\"M3.72 3.72a.75.75 0 0 1 1.06 0L8 6.94l3.22-3.22a.749.749 0 0 1 1.275.326.749.749 0 0 1-.215.734L9.06 8l3.22 3.22a.749.749 0 0 1-.326 1.275.749.749 0 0 1-.734-.215L8 9.06l-3.22 3.22a.751.751 0 0 1-1.042-.018.751.751 0 0 1-.018-1.042L6.94 8 3.72 4.78a.75.75 0 0 1 0-1.06Z\"/>",
  "x-circle": "<path d=\"M2.344 2.343h-.001a8 8 0 0 1 11.314 11.314A8.002 8.002 0 0 1 .234 10.089a8 8 0 0 1 2.11-7.746Zm1.06 10.253a6.5 6.5 0 1 0 9.108-9.275 6.5 6.5 0 0 0-9.108 9.275ZM6.03 4.97 8 6.94l1.97-1.97a.749.749 0 0 1 1.275.326.749.749 0 0 1-.215.734L9.06 8l1.97 1.97a.749.749 0 0 1-.326 1.275.749.749 0 0 1-.734-.215L8 9.06l-1.97 1.97a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734L6.94 8 4.97 6.03a.751.751 0 0 1 .018-1.042.751.751 0 0 1 1.042-.018Z\"/>",
  "dot-fill": "<path d=\"M8 4a4 4 0 1 1 0 8 4 4 0 0 1 0-8Z\"/>",
  "skip": "<path d=\"M8 0a8 8 0 1 1 0 16A8 8 0 0 1 8 0ZM1.5 8a6.5 6.5 0 1 0 13 0 6.5 6.5 0 0 0-13 0Zm9.78-2.22-5.5 5.5a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734l5.5-5.5a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042Z\"/>",
  "arrow-left": "<path d=\"M7.78 12.53a.75.75 0 0 1-1.06 0L2.47 8.28a.75.75 0 0 1 0-1.06l4.25-4.25a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042L4.81 7h7.44a.75.75 0 0 1 0 1.5H4.81l2.97 2.97a.75.75 0 0 1 0 1.06Z\"/>",
  "arrow-right": "<path d=\"M8.22 2.97a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.751.751 0 0 1-1.042-.018.751.751 0 0 1-.018-1.042l2.97-2.97H3.75a.75.75 0 0 1 0-1.5h7.44L8.22 4.03a.75.75 0 0 1 0-1.06Z\"/>",
  "chevron-right": "<path d=\"M6.22 3.22a.75.75 0 0 1 1.06 0l4.25 4.25a.75.75 0 0 1 0 1.06l-4.25 4.25a.751.751 0 0 1-1.042-.018.751.751 0 0 1-.018-1.042L9.94 8 6.22 4.28a.75.75 0 0 1 0-1.06Z\"/>",
  "chevron-down": "<path d=\"M12.78 5.22a.749.749 0 0 1 0 1.06l-4.25 4.25a.749.749 0 0 1-1.06 0L3.22 6.28a.749.749 0 1 1 1.06-1.06L8 8.939l3.72-3.719a.749.749 0 0 1 1.06 0Z\"/>",
  "chevron-left": "<path d=\"M9.78 12.78a.75.75 0 0 1-1.06 0L4.47 8.53a.75.75 0 0 1 0-1.06l4.25-4.25a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042L6.06 8l3.72 3.72a.75.75 0 0 1 0 1.06Z\"/>",
  "triangle-down": "<path d=\"m4.427 7.427 3.396 3.396a.25.25 0 0 0 .354 0l3.396-3.396A.25.25 0 0 0 11.396 7H4.604a.25.25 0 0 0-.177.427Z\"/>",
  "download": "<path d=\"M2.75 14A1.75 1.75 0 0 1 1 12.25v-2.5a.75.75 0 0 1 1.5 0v2.5c0 .138.112.25.25.25h10.5a.25.25 0 0 0 .25-.25v-2.5a.75.75 0 0 1 1.5 0v2.5A1.75 1.75 0 0 1 13.25 14Z\"/><path d=\"M7.25 7.689V2a.75.75 0 0 1 1.5 0v5.689l1.97-1.969a.749.749 0 1 1 1.06 1.06l-3.25 3.25a.749.749 0 0 1-1.06 0L4.22 6.78a.749.749 0 1 1 1.06-1.06l1.97 1.969Z\"/>",
  "link-external": "<path d=\"M3.75 2h3.5a.75.75 0 0 1 0 1.5h-3.5a.25.25 0 0 0-.25.25v8.5c0 .138.112.25.25.25h8.5a.25.25 0 0 0 .25-.25v-3.5a.75.75 0 0 1 1.5 0v3.5A1.75 1.75 0 0 1 12.25 14h-8.5A1.75 1.75 0 0 1 2 12.25v-8.5C2 2.784 2.784 2 3.75 2Zm6.854-1h4.146a.25.25 0 0 1 .25.25v4.146a.25.25 0 0 1-.427.177L13.03 4.03 9.28 7.78a.751.751 0 0 1-1.042-.018.751.751 0 0 1-.018-1.042l3.75-3.75-1.543-1.543A.25.25 0 0 1 10.604 1Z\"/>",
  "feed-rocket": "<path d=\"M8 16A8 8 0 1 1 8 0a8 8 0 0 1 0 16Zm3.031-12a4.38 4.38 0 0 0-3.097 1.283l-.23.229c-.156.157-.308.32-.452.49H5.65a.876.876 0 0 0-.746.417l-.856 1.388a.377.377 0 0 0 .21.556l1.552.477 1.35 1.35.478 1.553a.374.374 0 0 0 .555.21l1.389-.855a.876.876 0 0 0 .416-.746V8.747c.17-.144.333-.295.49-.452l.23-.23A4.379 4.379 0 0 0 12 4.969v-.093A.876.876 0 0 0 11.124 4Zm-5.107 7.144h-.001a.809.809 0 0 0-1.33-.881c-.395.394-.564 1.258-.62 1.62a.12.12 0 0 0 .035.108.12.12 0 0 0 .108.035c.362-.056 1.226-.225 1.62-.619a.803.803 0 0 0 .188-.263Z\"/>",
  "package": "<path d=\"m8.878.392 5.25 3.045c.54.314.872.89.872 1.514v6.098a1.75 1.75 0 0 1-.872 1.514l-5.25 3.045a1.75 1.75 0 0 1-1.756 0l-5.25-3.045A1.75 1.75 0 0 1 1 11.049V4.951c0-.624.332-1.201.872-1.514L7.122.392a1.75 1.75 0 0 1 1.756 0ZM7.875 1.69l-4.63 2.685L8 7.133l4.755-2.758-4.63-2.685a.248.248 0 0 0-.25 0ZM2.5 5.677v5.372c0 .09.047.171.125.216l4.625 2.683V8.432Zm6.25 8.271 4.625-2.683a.25.25 0 0 0 .125-.216V5.677L8.75 8.432Z\"/>",
  "inbox": "<path d=\"M2.8 2.06A1.75 1.75 0 0 1 4.41 1h7.18c.7 0 1.333.417 1.61 1.06l2.74 6.395c.04.093.06.194.06.295v4.5A1.75 1.75 0 0 1 14.25 15H1.75A1.75 1.75 0 0 1 0 13.25v-4.5c0-.101.02-.202.06-.295Zm1.61.44a.25.25 0 0 0-.23.152L1.887 8H4.75a.75.75 0 0 1 .6.3L6.625 10h2.75l1.275-1.7a.75.75 0 0 1 .6-.3h2.863L11.82 2.652a.25.25 0 0 0-.23-.152Zm10.09 7h-2.875l-1.275 1.7a.75.75 0 0 1-.6.3h-3.5a.75.75 0 0 1-.6-.3L4.375 9.5H1.5v3.75c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25Z\"/>",
  "issue-opened": "<path d=\"M8 9.5a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3Z\"/><path d=\"M8 0a8 8 0 1 1 0 16A8 8 0 0 1 8 0ZM1.5 8a6.5 6.5 0 1 0 13 0 6.5 6.5 0 0 0-13 0Z\"/>",
  "issue-closed": "<path d=\"M11.28 6.78a.75.75 0 0 0-1.06-1.06L7.25 8.69 5.78 7.22a.75.75 0 0 0-1.06 1.06l2 2a.75.75 0 0 0 1.06 0l3.5-3.5Z\"/><path d=\"M16 8A8 8 0 1 1 0 8a8 8 0 0 1 16 0Zm-1.5 0a6.5 6.5 0 1 0-13 0 6.5 6.5 0 0 0 13 0Z\"/>",
  "alert": "<path d=\"M6.457 1.047c.659-1.234 2.427-1.234 3.086 0l6.082 11.378A1.75 1.75 0 0 1 14.082 15H1.918a1.75 1.75 0 0 1-1.543-2.575Zm1.763.707a.25.25 0 0 0-.44 0L1.698 13.132a.25.25 0 0 0 .22.368h12.164a.25.25 0 0 0 .22-.368Zm.53 3.996v2.5a.75.75 0 0 1-1.5 0v-2.5a.75.75 0 0 1 1.5 0ZM9 11a1 1 0 1 1-2 0 1 1 0 0 1 2 0Z\"/>",
  "circle-slash": "<path d=\"M8 0a8 8 0 1 1 0 16A8 8 0 0 1 8 0ZM3.965 13.096a6.5 6.5 0 0 0 9.131-9.131ZM1.5 8a6.474 6.474 0 0 0 1.404 4.035l9.131-9.131A6.499 6.499 0 0 0 1.5 8Z\"/>",
  "milestone": "<path d=\"M7.75 0a.75.75 0 0 1 .75.75V3h3.634c.414 0 .814.147 1.13.414l2.07 1.75a1.75 1.75 0 0 1 0 2.672l-2.07 1.75a1.75 1.75 0 0 1-1.13.414H8.5v5.25a.75.75 0 0 1-1.5 0V10H2.75A1.75 1.75 0 0 1 1 8.25v-3.5C1 3.784 1.784 3 2.75 3H7V.75A.75.75 0 0 1 7.75 0Zm4.384 8.5a.25.25 0 0 0 .161-.06l2.07-1.75a.248.248 0 0 0 0-.38l-2.07-1.75a.25.25 0 0 0-.161-.06H2.75a.25.25 0 0 0-.25.25v3.5c0 .138.112.25.25.25h9.384Z\"/>",
  "versions": "<path d=\"M7.75 14A1.75 1.75 0 0 1 6 12.25v-8.5C6 2.784 6.784 2 7.75 2h6.5c.966 0 1.75.784 1.75 1.75v8.5A1.75 1.75 0 0 1 14.25 14Zm-.25-1.75c0 .138.112.25.25.25h6.5a.25.25 0 0 0 .25-.25v-8.5a.25.25 0 0 0-.25-.25h-6.5a.25.25 0 0 0-.25.25ZM4.9 3.508a.75.75 0 0 1-.274 1.025.249.249 0 0 0-.126.217v6.5c0 .09.048.173.126.217a.75.75 0 0 1-.752 1.298A1.75 1.75 0 0 1 3 11.25v-6.5c0-.649.353-1.214.874-1.516a.75.75 0 0 1 1.025.274ZM1.625 5.533h.001a.249.249 0 0 0-.126.217v4.5c0 .09.048.173.126.217a.75.75 0 0 1-.752 1.298A1.748 1.748 0 0 1 0 10.25v-4.5a1.748 1.748 0 0 1 .873-1.516.75.75 0 1 1 .752 1.299Z\"/>",
  "file-diff": "<path d=\"M1 1.75C1 .784 1.784 0 2.75 0h7.586c.464 0 .909.184 1.237.513l2.914 2.914c.329.328.513.773.513 1.237v9.586A1.75 1.75 0 0 1 13.25 16H2.75A1.75 1.75 0 0 1 1 14.25Zm1.75-.25a.25.25 0 0 0-.25.25v12.5c0 .138.112.25.25.25h10.5a.25.25 0 0 0 .25-.25V4.664a.25.25 0 0 0-.073-.177l-2.914-2.914a.25.25 0 0 0-.177-.073ZM8 3.25a.75.75 0 0 1 .75.75v1.5h1.5a.75.75 0 0 1 0 1.5h-1.5v1.5a.75.75 0 0 1-1.5 0V7h-1.5a.75.75 0 0 1 0-1.5h1.5V4A.75.75 0 0 1 8 3.25Zm-3 8a.75.75 0 0 1 .75-.75h4.5a.75.75 0 0 1 0 1.5h-4.5a.75.75 0 0 1-.75-.75Z\"/>",
  "comment-discussion": "<path d=\"M1.75 1h8.5c.966 0 1.75.784 1.75 1.75v5.5A1.75 1.75 0 0 1 10.25 10H7.061l-2.574 2.573A1.458 1.458 0 0 1 2 11.543V10h-.25A1.75 1.75 0 0 1 0 8.25v-5.5C0 1.784.784 1 1.75 1ZM1.5 2.75v5.5c0 .138.112.25.25.25h1a.75.75 0 0 1 .75.75v2.19l2.72-2.72a.749.749 0 0 1 .53-.22h3.5a.25.25 0 0 0 .25-.25v-5.5a.25.25 0 0 0-.25-.25h-8.5a.25.25 0 0 0-.25.25Zm13 2a.25.25 0 0 0-.25-.25h-.5a.75.75 0 0 1 0-1.5h.5c.966 0 1.75.784 1.75 1.75v5.5A1.75 1.75 0 0 1 14.25 12H14v1.543a1.458 1.458 0 0 1-2.487 1.03L9.22 12.28a.749.749 0 0 1 .326-1.275.749.749 0 0 1 .734.215l2.22 2.22v-2.19a.75.75 0 0 1 .75-.75h1a.25.25 0 0 0 .25-.25Z\"/>",
  "checklist": "<path d=\"M2.5 1.75v11.5c0 .138.112.25.25.25h3.17a.75.75 0 0 1 0 1.5H2.75A1.75 1.75 0 0 1 1 13.25V1.75C1 .784 1.784 0 2.75 0h8.5C12.216 0 13 .784 13 1.75v7.736a.75.75 0 0 1-1.5 0V1.75a.25.25 0 0 0-.25-.25h-8.5a.25.25 0 0 0-.25.25Zm13.274 9.537v-.001l-4.557 4.45a.75.75 0 0 1-1.055-.008l-1.943-1.95a.75.75 0 0 1 1.062-1.058l1.419 1.425 4.026-3.932a.75.75 0 1 1 1.048 1.074ZM4.75 4h4.5a.75.75 0 0 1 0 1.5h-4.5a.75.75 0 0 1 0-1.5ZM4 7.75A.75.75 0 0 1 4.75 7h2a.75.75 0 0 1 0 1.5h-2A.75.75 0 0 1 4 7.75Z\"/>",
  "beaker": "<path d=\"M5 5.782V2.5h-.25a.75.75 0 0 1 0-1.5h6.5a.75.75 0 0 1 0 1.5H11v3.282l3.666 5.76C15.619 13.04 14.543 15 12.767 15H3.233c-1.776 0-2.852-1.96-1.899-3.458Zm-2.4 6.565a.75.75 0 0 0 .633 1.153h9.534a.75.75 0 0 0 .633-1.153L12.225 10.5h-8.45ZM9.5 2.5h-3V6c0 .143-.04.283-.117.403L4.73 9h6.54L9.617 6.403A.746.746 0 0 1 9.5 6Z\"/>",
  "tools": "<path d=\"M5.433 2.304A4.492 4.492 0 0 0 3.5 6c0 1.598.832 3.002 2.09 3.802.518.328.929.923.902 1.64v.008l-.164 3.337a.75.75 0 1 1-1.498-.073l.163-3.33c.002-.085-.05-.216-.207-.316A5.996 5.996 0 0 1 2 6a5.993 5.993 0 0 1 2.567-4.92 1.482 1.482 0 0 1 1.673-.04c.462.296.76.827.76 1.423v2.82c0 .082.041.16.11.206l.75.51a.25.25 0 0 0 .28 0l.75-.51A.249.249 0 0 0 9 5.282V2.463c0-.596.298-1.127.76-1.423a1.482 1.482 0 0 1 1.673.04A5.993 5.993 0 0 1 14 6a5.996 5.996 0 0 1-2.786 5.068c-.157.1-.209.23-.207.315l.163 3.33a.752.752 0 0 1-1.094.714.75.75 0 0 1-.404-.64l-.164-3.345c-.027-.717.384-1.312.902-1.64A4.495 4.495 0 0 0 12.5 6a4.492 4.492 0 0 0-1.933-3.696c-.024.017-.067.067-.067.16v2.818a1.75 1.75 0 0 1-.767 1.448l-.75.51a1.75 1.75 0 0 1-1.966 0l-.75-.51A1.75 1.75 0 0 1 5.5 5.282V2.463c0-.092-.043-.142-.067-.159Z\"/>",
  "zap": "<path d=\"M9.504.43a1.516 1.516 0 0 1 2.437 1.713L10.415 5.5h2.123c1.57 0 2.346 1.909 1.22 3.004l-7.34 7.142a1.249 1.249 0 0 1-.871.354h-.302a1.25 1.25 0 0 1-1.157-1.723L5.633 10.5H3.462c-1.57 0-2.346-1.909-1.22-3.004L9.503.429Zm1.047 1.074L3.286 8.571A.25.25 0 0 0 3.462 9H6.75a.75.75 0 0 1 .694 1.034l-1.713 4.188 6.982-6.793A.25.25 0 0 0 12.538 7H9.25a.75.75 0 0 1-.683-1.06l2.008-4.418.003-.006a.036.036 0 0 0-.004-.009l-.006-.006-.008-.001c-.003 0-.006.002-.009.004Z\"/>",
  "pulse": "<path d=\"M6 2c.306 0 .582.187.696.471L10 10.731l1.304-3.26A.751.751 0 0 1 12 7h3.25a.75.75 0 0 1 0 1.5h-2.742l-1.812 4.528a.751.751 0 0 1-1.392 0L6 4.77 4.696 8.03A.75.75 0 0 1 4 8.5H.75a.75.75 0 0 1 0-1.5h2.742l1.812-4.529A.751.751 0 0 1 6 2Z\"/>",
  "calendar": "<path d=\"M4.75 0a.75.75 0 0 1 .75.75V2h5V.75a.75.75 0 0 1 1.5 0V2h1.25c.966 0 1.75.784 1.75 1.75v10.5A1.75 1.75 0 0 1 13.25 16H2.75A1.75 1.75 0 0 1 1 14.25V3.75C1 2.784 1.784 2 2.75 2H4V.75A.75.75 0 0 1 4.75 0ZM2.5 7.5v6.75c0 .138.112.25.25.25h10.5a.25.25 0 0 0 .25-.25V7.5Zm10.75-4H2.75a.25.25 0 0 0-.25.25V6h11V3.75a.25.25 0 0 0-.25-.25Z\"/>",
  "gear": "<path d=\"M8 0a8.2 8.2 0 0 1 .701.031C9.444.095 9.99.645 10.16 1.29l.288 1.107c.018.066.079.158.212.224.231.114.454.243.668.386.123.082.233.09.299.071l1.103-.303c.644-.176 1.392.021 1.82.63.27.385.506.792.704 1.218.315.675.111 1.422-.364 1.891l-.814.806c-.049.048-.098.147-.088.294.016.257.016.515 0 .772-.01.147.038.246.088.294l.814.806c.475.469.679 1.216.364 1.891a7.977 7.977 0 0 1-.704 1.217c-.428.61-1.176.807-1.82.63l-1.102-.302c-.067-.019-.177-.011-.3.071a5.909 5.909 0 0 1-.668.386c-.133.066-.194.158-.211.224l-.29 1.106c-.168.646-.715 1.196-1.458 1.26a8.006 8.006 0 0 1-1.402 0c-.743-.064-1.289-.614-1.458-1.26l-.289-1.106c-.018-.066-.079-.158-.212-.224a5.738 5.738 0 0 1-.668-.386c-.123-.082-.233-.09-.299-.071l-1.103.303c-.644.176-1.392-.021-1.82-.63a8.12 8.12 0 0 1-.704-1.218c-.315-.675-.111-1.422.363-1.891l.815-.806c.05-.048.098-.147.088-.294a6.214 6.214 0 0 1 0-.772c.01-.147-.038-.246-.088-.294l-.815-.806C.635 6.045.431 5.298.746 4.623a7.92 7.92 0 0 1 .704-1.217c.428-.61 1.176-.807 1.82-.63l1.102.302c.067.019.177.011.3-.071.214-.143.437-.272.668-.386.133-.066.194-.158.211-.224l.29-1.106C6.009.645 6.556.095 7.299.03 7.53.01 7.764 0 8 0Zm-.571 1.525c-.036.003-.108.036-.137.146l-.289 1.105c-.147.561-.549.967-.998 1.189-.173.086-.34.183-.5.29-.417.278-.97.423-1.529.27l-1.103-.303c-.109-.03-.175.016-.195.045-.22.312-.412.644-.573.99-.014.031-.021.11.059.19l.815.806c.411.406.562.957.53 1.456a4.709 4.709 0 0 0 0 .582c.032.499-.119 1.05-.53 1.456l-.815.806c-.081.08-.073.159-.059.19.162.346.353.677.573.989.02.03.085.076.195.046l1.102-.303c.56-.153 1.113-.008 1.53.27.161.107.328.204.501.29.447.222.85.629.997 1.189l.289 1.105c.029.109.101.143.137.146a6.6 6.6 0 0 0 1.142 0c.036-.003.108-.036.137-.146l.289-1.105c.147-.561.549-.967.998-1.189.173-.086.34-.183.5-.29.417-.278.97-.423 1.529-.27l1.103.303c.109.029.175-.016.195-.045.22-.313.411-.644.573-.99.014-.031.021-.11-.059-.19l-.815-.806c-.411-.406-.562-.957-.53-1.456a4.709 4.709 0 0 0 0-.582c-.032-.499.119-1.05.53-1.456l.815-.806c.081-.08.073-.159.059-.19a6.464 6.464 0 0 0-.573-.989c-.02-.03-.085-.076-.195-.046l-1.102.303c-.56.153-1.113.008-1.53-.27a4.44 4.44 0 0 0-.501-.29c-.447-.222-.85-.629-.997-1.189l-.289-1.105c-.029-.11-.101-.143-.137-.146a6.6 6.6 0 0 0-1.142 0ZM11 8a3 3 0 1 1-6 0 3 3 0 0 1 6 0ZM9.5 8a1.5 1.5 0 1 0-3.001.001A1.5 1.5 0 0 0 9.5 8Z\"/>",
  "workflow": "<path d=\"M0 1.75C0 .784.784 0 1.75 0h3.5C6.216 0 7 .784 7 1.75v3.5A1.75 1.75 0 0 1 5.25 7H4v4a1 1 0 0 0 1 1h4v-1.25C9 9.784 9.784 9 10.75 9h3.5c.966 0 1.75.784 1.75 1.75v3.5A1.75 1.75 0 0 1 14.25 16h-3.5A1.75 1.75 0 0 1 9 14.25v-.75H5A2.5 2.5 0 0 1 2.5 11V7h-.75A1.75 1.75 0 0 1 0 5.25Zm1.75-.25a.25.25 0 0 0-.25.25v3.5c0 .138.112.25.25.25h3.5a.25.25 0 0 0 .25-.25v-3.5a.25.25 0 0 0-.25-.25Zm9 9a.25.25 0 0 0-.25.25v3.5c0 .138.112.25.25.25h3.5a.25.25 0 0 0 .25-.25v-3.5a.25.25 0 0 0-.25-.25Z\"/>",
  "filter": "<path d=\"M.75 3h14.5a.75.75 0 0 1 0 1.5H.75a.75.75 0 0 1 0-1.5ZM3 7.75A.75.75 0 0 1 3.75 7h8.5a.75.75 0 0 1 0 1.5h-8.5A.75.75 0 0 1 3 7.75Zm3 4a.75.75 0 0 1 .75-.75h2.5a.75.75 0 0 1 0 1.5h-2.5a.75.75 0 0 1-.75-.75Z\"/>",
  "archive": "<path d=\"M0 2.75C0 1.784.784 1 1.75 1h12.5c.966 0 1.75.784 1.75 1.75v1.5A1.75 1.75 0 0 1 14.25 6H1.75A1.75 1.75 0 0 1 0 4.25ZM1.75 7a.75.75 0 0 1 .75.75v5.5c0 .138.112.25.25.25h10.5a.25.25 0 0 0 .25-.25v-5.5a.75.75 0 0 1 1.5 0v5.5A1.75 1.75 0 0 1 13.25 15H2.75A1.75 1.75 0 0 1 1 13.25v-5.5A.75.75 0 0 1 1.75 7Zm0-4.5a.25.25 0 0 0-.25.25v1.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25v-1.5a.25.25 0 0 0-.25-.25ZM6.25 8h3.5a.75.75 0 0 1 0 1.5h-3.5a.75.75 0 0 1 0-1.5Z\"/>",
  "pin": "<path d=\"m11.294.984 3.722 3.722a1.75 1.75 0 0 1-.504 2.826l-1.327.613a3.089 3.089 0 0 0-1.707 2.084l-.584 2.454c-.317 1.332-1.972 1.8-2.94.832L5.75 11.311 1.78 15.28a.749.749 0 1 1-1.06-1.06l3.969-3.97-2.204-2.204c-.968-.968-.5-2.623.832-2.94l2.454-.584a3.08 3.08 0 0 0 2.084-1.707l.613-1.327a1.75 1.75 0 0 1 2.826-.504ZM6.283 9.723l2.732 2.731a.25.25 0 0 0 .42-.119l.584-2.454a4.586 4.586 0 0 1 2.537-3.098l1.328-.613a.25.25 0 0 0 .072-.404l-3.722-3.722a.25.25 0 0 0-.404.072l-.613 1.328a4.584 4.584 0 0 1-3.098 2.537l-2.454.584a.25.25 0 0 0-.119.42l2.731 2.732Z\"/>",
  "bell": "<path d=\"M8 16a2 2 0 0 0 1.985-1.75c.017-.137-.097-.25-.235-.25h-3.5c-.138 0-.252.113-.235.25A2 2 0 0 0 8 16ZM3 5a5 5 0 0 1 10 0v2.947c0 .05.015.098.042.139l1.703 2.555A1.519 1.519 0 0 1 13.482 13H2.518a1.516 1.516 0 0 1-1.263-2.36l1.703-2.554A.255.255 0 0 0 3 7.947Zm5-3.5A3.5 3.5 0 0 0 4.5 5v2.947c0 .346-.102.683-.294.97l-1.703 2.556a.017.017 0 0 0-.003.01l.001.006c0 .002.002.004.004.006l.006.004.007.001h10.964l.007-.001.006-.004.004-.006.001-.007a.017.017 0 0 0-.003-.01l-1.703-2.554a1.745 1.745 0 0 1-.294-.97V5A3.5 3.5 0 0 0 8 1.5Z\"/>",
  "home": "<path d=\"M6.906.664a1.749 1.749 0 0 1 2.187 0l5.25 4.2c.415.332.657.835.657 1.367v7.019A1.75 1.75 0 0 1 13.25 15h-3.5a.75.75 0 0 1-.75-.75V9H7v5.25a.75.75 0 0 1-.75.75h-3.5A1.75 1.75 0 0 1 1 13.25V6.23c0-.531.242-1.034.657-1.366l5.25-4.2Zm1.25 1.171a.25.25 0 0 0-.312 0l-5.25 4.2a.25.25 0 0 0-.094.196v7.019c0 .138.112.25.25.25H5.5V8.25a.75.75 0 0 1 .75-.75h3.5a.75.75 0 0 1 .75.75v5.25h2.75a.25.25 0 0 0 .25-.25V6.23a.25.25 0 0 0-.094-.195Z\"/>",
  "organization": "<path d=\"M1.75 16A1.75 1.75 0 0 1 0 14.25V1.75C0 .784.784 0 1.75 0h8.5C11.216 0 12 .784 12 1.75v12.5c0 .085-.006.168-.018.25h2.268a.25.25 0 0 0 .25-.25V8.285a.25.25 0 0 0-.111-.208l-1.055-.703a.749.749 0 1 1 .832-1.248l1.055.703c.487.325.779.871.779 1.456v5.965A1.75 1.75 0 0 1 14.25 16h-3.5a.766.766 0 0 1-.197-.026c-.099.017-.2.026-.303.026h-3a.75.75 0 0 1-.75-.75V14h-1v1.25a.75.75 0 0 1-.75.75Zm-.25-1.75c0 .138.112.25.25.25H4v-1.25a.75.75 0 0 1 .75-.75h2.5a.75.75 0 0 1 .75.75v1.25h2.25a.25.25 0 0 0 .25-.25V1.75a.25.25 0 0 0-.25-.25h-8.5a.25.25 0 0 0-.25.25ZM3.75 6h.5a.75.75 0 0 1 0 1.5h-.5a.75.75 0 0 1 0-1.5ZM3 3.75A.75.75 0 0 1 3.75 3h.5a.75.75 0 0 1 0 1.5h-.5A.75.75 0 0 1 3 3.75Zm4 3A.75.75 0 0 1 7.75 6h.5a.75.75 0 0 1 0 1.5h-.5A.75.75 0 0 1 7 6.75ZM7.75 3h.5a.75.75 0 0 1 0 1.5h-.5a.75.75 0 0 1 0-1.5ZM3 9.75A.75.75 0 0 1 3.75 9h.5a.75.75 0 0 1 0 1.5h-.5A.75.75 0 0 1 3 9.75ZM7.75 9h.5a.75.75 0 0 1 0 1.5h-.5a.75.75 0 0 1 0-1.5Z\"/>",
  "stack": "<path d=\"M7.122.392a1.75 1.75 0 0 1 1.756 0l5.003 2.902c.83.481.83 1.68 0 2.162L8.878 8.358a1.75 1.75 0 0 1-1.756 0L2.119 5.456a1.251 1.251 0 0 1 0-2.162ZM8.125 1.69a.248.248 0 0 0-.25 0l-4.63 2.685 4.63 2.685a.248.248 0 0 0 .25 0l4.63-2.685ZM1.601 7.789a.75.75 0 0 1 1.025-.273l5.249 3.044a.248.248 0 0 0 .25 0l5.249-3.044a.75.75 0 0 1 .752 1.298l-5.248 3.044a1.75 1.75 0 0 1-1.756 0L1.874 8.814A.75.75 0 0 1 1.6 7.789Zm0 3.5a.75.75 0 0 1 1.025-.273l5.249 3.044a.248.248 0 0 0 .25 0l5.249-3.044a.75.75 0 0 1 .752 1.298l-5.248 3.044a1.75 1.75 0 0 1-1.756 0l-5.248-3.044a.75.75 0 0 1-.273-1.025Z\"/>",
  "git-compare": "<path d=\"M9.573.677A.25.25 0 0 1 10 .854V2.5h1A2.5 2.5 0 0 1 13.5 5v5.628a2.251 2.251 0 1 1-1.5 0V5a1 1 0 0 0-1-1h-1v1.646a.25.25 0 0 1-.427.177L7.177 3.427a.25.25 0 0 1 0-.354ZM6 12v-1.646a.25.25 0 0 1 .427-.177l2.396 2.396a.25.25 0 0 1 0 .354l-2.396 2.396A.25.25 0 0 1 6 15.146V13.5H5A2.5 2.5 0 0 1 2.5 11V5.372a2.25 2.25 0 1 1 1.5 0V11a1 1 0 0 0 1 1ZM4 3.25a.75.75 0 1 0-1.5 0 .75.75 0 0 0 1.5 0ZM12.75 12a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Z\"/>",
  "file-directory": "<path d=\"M0 2.75C0 1.784.784 1 1.75 1H5c.55 0 1.07.26 1.4.7l.9 1.2a.25.25 0 0 0 .2.1h6.75c.966 0 1.75.784 1.75 1.75v8.5A1.75 1.75 0 0 1 14.25 15H1.75A1.75 1.75 0 0 1 0 13.25Zm1.75-.25a.25.25 0 0 0-.25.25v10.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25v-8.5a.25.25 0 0 0-.25-.25H7.5c-.55 0-1.07-.26-1.4-.7l-.9-1.2a.25.25 0 0 0-.2-.1Z\"/>",
  "terminal": "<path d=\"M0 2.75C0 1.784.784 1 1.75 1h12.5c.966 0 1.75.784 1.75 1.75v10.5A1.75 1.75 0 0 1 14.25 15H1.75A1.75 1.75 0 0 1 0 13.25Zm1.75-.25a.25.25 0 0 0-.25.25v10.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25V2.75a.25.25 0 0 0-.25-.25ZM7.25 8a.749.749 0 0 1-.22.53l-2.25 2.25a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734L5.44 8 3.72 6.28a.749.749 0 0 1 .326-1.275.749.749 0 0 1 .734.215l2.25 2.25c.141.14.22.331.22.53Zm1.5 1.5h3a.75.75 0 0 1 0 1.5h-3a.75.75 0 0 1 0-1.5Z\"/>",
  "stop": "<path d=\"M4.47.22A.749.749 0 0 1 5 0h6c.199 0 .389.079.53.22l4.25 4.25c.141.14.22.331.22.53v6a.749.749 0 0 1-.22.53l-4.25 4.25A.749.749 0 0 1 11 16H5a.749.749 0 0 1-.53-.22L.22 11.53A.749.749 0 0 1 0 11V5c0-.199.079-.389.22-.53Zm.84 1.28L1.5 5.31v5.38l3.81 3.81h5.38l3.81-3.81V5.31L10.69 1.5ZM8 4a.75.75 0 0 1 .75.75v3.5a.75.75 0 0 1-1.5 0v-3.5A.75.75 0 0 1 8 4Zm0 8a1 1 0 1 1 0-2 1 1 0 0 1 0 2Z\"/>",
  "stopwatch": "<path d=\"M5.75.75A.75.75 0 0 1 6.5 0h3a.75.75 0 0 1 0 1.5h-.75v1l-.001.041a6.724 6.724 0 0 1 3.464 1.435l.007-.006.75-.75a.749.749 0 0 1 1.275.326.749.749 0 0 1-.215.734l-.75.75-.006.007a6.75 6.75 0 1 1-10.548 0L2.72 5.03l-.75-.75a.751.751 0 0 1 .018-1.042.751.751 0 0 1 1.042-.018l.75.75.007.006A6.72 6.72 0 0 1 7.25 2.541V1.5H6.5a.75.75 0 0 1-.75-.75ZM8 14.5a5.25 5.25 0 1 0-.001-10.501A5.25 5.25 0 0 0 8 14.5Zm.389-6.7 1.33-1.33a.75.75 0 1 1 1.061 1.06L9.45 8.861A1.503 1.503 0 0 1 8 10.75a1.499 1.499 0 1 1 .389-2.95Z\"/>",
  "verified": "<path d=\"m9.585.52.929.68c.153.112.331.186.518.215l1.138.175a2.678 2.678 0 0 1 2.24 2.24l.174 1.139c.029.187.103.365.215.518l.68.928a2.677 2.677 0 0 1 0 3.17l-.68.928a1.174 1.174 0 0 0-.215.518l-.175 1.138a2.678 2.678 0 0 1-2.241 2.241l-1.138.175a1.17 1.17 0 0 0-.518.215l-.928.68a2.677 2.677 0 0 1-3.17 0l-.928-.68a1.174 1.174 0 0 0-.518-.215L3.83 14.41a2.678 2.678 0 0 1-2.24-2.24l-.175-1.138a1.17 1.17 0 0 0-.215-.518l-.68-.928a2.677 2.677 0 0 1 0-3.17l.68-.928c.112-.153.186-.331.215-.518l.175-1.14a2.678 2.678 0 0 1 2.24-2.24l1.139-.175c.187-.029.365-.103.518-.215l.928-.68a2.677 2.677 0 0 1 3.17 0ZM7.303 1.728l-.927.68a2.67 2.67 0 0 1-1.18.489l-1.137.174a1.179 1.179 0 0 0-.987.987l-.174 1.136a2.677 2.677 0 0 1-.489 1.18l-.68.928a1.18 1.18 0 0 0 0 1.394l.68.927c.256.348.424.753.489 1.18l.174 1.137c.078.509.478.909.987.987l1.136.174a2.67 2.67 0 0 1 1.18.489l.928.68c.414.305.979.305 1.394 0l.927-.68a2.67 2.67 0 0 1 1.18-.489l1.137-.174a1.18 1.18 0 0 0 .987-.987l.174-1.136a2.67 2.67 0 0 1 .489-1.18l.68-.928a1.176 1.176 0 0 0 0-1.394l-.68-.927a2.686 2.686 0 0 1-.489-1.18l-.174-1.137a1.179 1.179 0 0 0-.987-.987l-1.136-.174a2.677 2.677 0 0 1-1.18-.489l-.928-.68a1.176 1.176 0 0 0-1.394 0ZM11.28 6.78l-3.75 3.75a.75.75 0 0 1-1.06 0L4.72 8.78a.751.751 0 0 1 .018-1.042.751.751 0 0 1 1.042-.018L7 8.94l3.22-3.22a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042Z\"/>",
  "person": "<path d=\"M10.561 8.073a6.005 6.005 0 0 1 3.432 5.142.75.75 0 1 1-1.498.07 4.5 4.5 0 0 0-8.99 0 .75.75 0 0 1-1.498-.07 6.004 6.004 0 0 1 3.431-5.142 3.999 3.999 0 1 1 5.123 0ZM10.5 5a2.5 2.5 0 1 0-5 0 2.5 2.5 0 0 0 5 0Z\"/>",
  "repo-clone": "<path d=\"M3.5 0A2.5 2.5 0 0 0 1 2.5v9A2.5 2.5 0 0 0 3.5 14h2.75a.75.75 0 0 0 0-1.5H3.5a1 1 0 0 1 0-2h2.75a.75.75 0 0 0 0-1.5H3.5c-.356 0-.694.074-1 .208V2.5a1 1 0 0 1 1-1h8v2.75a.75.75 0 0 0 1.5 0V.75a.75.75 0 0 0-.75-.75H3.5Z\"/><path d=\"M8 8.058C8 7.023 8.75 6 9.887 6h5.363a.75.75 0 0 1 .75.75v8.5a.75.75 0 0 1-.75.75h-5A2.25 2.25 0 0 1 8 13.75Zm6.5 3.442v-4H9.887c-.07 0-.156.031-.238.125a.663.663 0 0 0-.149.433v3.57c.235-.083.487-.128.75-.128Zm-5 2.25c0 .414.336.75.75.75h4.25V13h-4.25a.75.75 0 0 0-.75.75Z\"/>",
  "paperclip": "<path d=\"M12.212 3.02a1.753 1.753 0 0 0-2.478.003l-5.83 5.83a3.007 3.007 0 0 0-.88 2.127c0 .795.315 1.551.88 2.116.567.567 1.333.89 2.126.89.79 0 1.548-.321 2.116-.89l5.48-5.48a.75.75 0 0 1 1.061 1.06l-5.48 5.48a4.492 4.492 0 0 1-3.177 1.33c-1.2 0-2.345-.487-3.187-1.33a4.483 4.483 0 0 1-1.32-3.177c0-1.195.475-2.341 1.32-3.186l5.83-5.83a3.25 3.25 0 0 1 5.553 2.297c0 .863-.343 1.691-.953 2.301L7.439 12.39c-.375.377-.884.59-1.416.593a1.998 1.998 0 0 1-1.412-.593 1.992 1.992 0 0 1 0-2.828l5.48-5.48a.751.751 0 0 1 1.042.018.751.751 0 0 1 .018 1.042l-5.48 5.48a.492.492 0 0 0 0 .707.499.499 0 0 0 .352.154.51.51 0 0 0 .356-.154l5.833-5.827a1.755 1.755 0 0 0 0-2.481Z\"/>",
  "kebab-horizontal": "<path d=\"M8 9a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3ZM1.5 9a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3Zm13 0a1.5 1.5 0 1 0 0-3 1.5 1.5 0 0 0 0 3Z\"/>",
  "rows": "<path d=\"M16 10.75v2.5A1.75 1.75 0 0 1 14.25 15H1.75A1.75 1.75 0 0 1 0 13.25v-2.5C0 9.784.784 9 1.75 9h12.5c.966 0 1.75.784 1.75 1.75Zm0-8v2.5A1.75 1.75 0 0 1 14.25 7H1.75A1.75 1.75 0 0 1 0 5.25v-2.5C0 1.784.784 1 1.75 1h12.5c.966 0 1.75.784 1.75 1.75Zm-1.75-.25H1.75a.25.25 0 0 0-.25.25v2.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25v-2.5a.25.25 0 0 0-.25-.25Zm0 8H1.75a.25.25 0 0 0-.25.25v2.5c0 .138.112.25.25.25h12.5a.25.25 0 0 0 .25-.25v-2.5a.25.25 0 0 0-.25-.25Z\"/>",
  "arrow-up-right": "<path d=\"M4.53 4.75A.75.75 0 0 1 5.28 4h6.01a.75.75 0 0 1 .75.75v6.01a.75.75 0 0 1-1.5 0v-4.2l-5.26 5.261a.749.749 0 0 1-1.275-.326.749.749 0 0 1 .215-.734L9.48 5.5h-4.2a.75.75 0 0 1-.75-.75Z\"/>",
  "sidebar-collapse": "<path d=\"M6.823 7.823a.25.25 0 0 1 0 .354l-2.396 2.396A.25.25 0 0 1 4 10.396V5.604a.25.25 0 0 1 .427-.177Z\"/><path d=\"M1.75 0h12.5C15.216 0 16 .784 16 1.75v12.5A1.75 1.75 0 0 1 14.25 16H1.75A1.75 1.75 0 0 1 0 14.25V1.75C0 .784.784 0 1.75 0ZM1.5 1.75v12.5c0 .138.112.25.25.25H9.5v-13H1.75a.25.25 0 0 0-.25.25ZM11 14.5h3.25a.25.25 0 0 0 .25-.25V1.75a.25.25 0 0 0-.25-.25H11Z\"/>",
  "sidebar-expand": "<path d=\"m4.177 7.823 2.396-2.396A.25.25 0 0 1 7 5.604v4.792a.25.25 0 0 1-.427.177L4.177 8.177a.25.25 0 0 1 0-.354Z\"/><path d=\"M0 1.75C0 .784.784 0 1.75 0h12.5C15.216 0 16 .784 16 1.75v12.5A1.75 1.75 0 0 1 14.25 16H1.75A1.75 1.75 0 0 1 0 14.25Zm1.75-.25a.25.25 0 0 0-.25.25v12.5c0 .138.112.25.25.25H9.5v-13Zm12.5 13a.25.25 0 0 0 .25-.25V1.75a.25.25 0 0 0-.25-.25H11v13Z\"/>"
}
@@AGENT_STATUS_FILE@@ dispatch.py
"""Plan and verify local agent handoffs. No job is launched and no check string is executed."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import unicodedata

from forge import swarm_feed
from forge.view import command, git
from pr import ROOT, main, snapshot

PLANS = ROOT / ".agent-status" / "plans"


def need(condition, message):
    if not condition:
        raise ValueError(message)


def unique(items):
    data = dict(items)
    need(len(data) == len(items), "Duplicate JSON field")
    return data


def read(path, limit=256 * 1024):
    need(path.is_file() and not path.is_symlink() and path.stat().st_size <= limit,
         f"Expected a local plan file up to {limit // 1024} KiB")
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def identifier(value):
    need(isinstance(value, str) and re.fullmatch(r"[a-z][a-z0-9-]{0,63}", value)
         and value not in swarm_feed.RESERVED, "Use lowercase names and hyphens")
    return value


def digest(data):
    return hashlib.sha256(data).hexdigest()


def catalog(base, project):
    entries = {}
    for item in command("ls-tree", "-rz", base, "--", "skills").split(b"\0"):
        if not item:
            continue
        meta, name = item.split(b"\t", 1)
        mode, kind, oid = meta.decode().split()
        parts = name.decode().split("/")
        if parts[-1] != "SKILL.md" or mode not in ("100644", "100755"):
            continue
        if len(parts) != 3 and not (len(parts) == 4 and parts[1] == project):
            continue
        skill = identifier(parts[-2])
        need(skill not in entries, f"Ambiguous skill {skill} in project {project}")
        raw = command("cat-file", "blob", oid)
        front = raw.decode().split("---", 2)
        need(len(front) == 3 and not front[0].strip(), f"Missing frontmatter in {skill}")
        title = re.search(r"^name:\s*(.+)$", front[1], re.M)
        desc = re.search(r"^description:\s*(.+)$", front[1], re.M)
        need(title and title[1].strip() == skill and desc, f"Check name and description in {skill}")
        entries[skill] = dict(path=name.decode(), sha256=digest(raw), description=desc[1].strip())
    return entries


def scope(raw):
    need(isinstance(raw, str) and 0 < len(raw) < 300, "Missing relative write scope")
    parts = unicodedata.normalize("NFC", raw).casefold().split("/")
    need(all(re.fullmatch(r"[\w +.@()-]+", part) and part.strip() == part
             and part not in ("", ".", "..", ".git", ".agent-status", ".herdr-monitor",
                              "local-view", "monitor-output") for part in parts), "Invalid write scope")
    cursor = ROOT
    for part in raw.split("/"):
        cursor = cursor / part
        need(not cursor.is_symlink(), "Write scope crosses a symlink")
    return parts


def validate(plan, base):
    header = {"id", "project", "objective", "guardrails", "invariants", "prediction", "jobs"}
    need(isinstance(plan, dict) and set(plan) == header, "Use the exact fields in docs/dispatch-example.json")
    identifier(plan["id"])
    project = identifier(plan["project"])
    for field in ("objective", "prediction"):
        swarm_feed.label(plan[field], 800)
    for field in ("guardrails", "invariants"):
        need(isinstance(plan[field], list) and 0 < len(plan[field]) <= 32, f"Missing {field}")
        for item in plan[field]:
            swarm_feed.label(item, 500)
    skills = catalog(base, project)
    jobs = plan["jobs"]
    need(isinstance(jobs, list) and 1 <= len(jobs) <= 64, "Provide 1 to 64 jobs")
    paths, owners, pending, used = [], set(), {}, {}
    makers, reviews = set(), []
    for job in jobs:
        need(isinstance(job, dict) and set(job) == {"id", "owner", "role", "skill", "why", "after",
                                                    "writes", "deliverable", "check"}, "Invalid job fields")
        key, owner = identifier(job["id"]), identifier(job["owner"])
        need(key not in pending and owner not in owners, f"Duplicate job or owner at {key}")
        owners.add(owner)
        for field in ("why", "deliverable", "check"):
            swarm_feed.label(job[field], 500)
        skill = identifier(job["skill"])
        need(skill in skills, f"{key} needs an unavailable skill {skill}")
        used[skill] = skills[skill]
        role = job["role"]
        need(role in ("maker", "analyst", "challenger", "reviewer"), f"Unknown role at {key}")
        if role == "maker":
            makers.add(key)
        if role == "reviewer":
            reviews.append(key)
        deps = job["after"]
        need(isinstance(deps, list) and len(deps) <= 64, f"Invalid dependencies at {key}")
        pending[key] = {identifier(ref) for ref in deps}
        need(len(deps) == len(pending[key]), f"Repeated dependency at {key}")
        writes = job["writes"]
        need(isinstance(writes, list) and len(writes) <= 32 and (role == "maker") == bool(writes),
             f"Give each maker a write scope. Keep other roles read-only at {key}")
        for raw in writes:
            parts = scope(raw)
            for other, prior in paths:
                n = min(len(parts), len(prior))
                need(parts[:n] != prior[:n], f"Overlapping write scopes at {other} and {key}")
            paths.append((key, parts))
    need(not makers or reviews, "Assign an independent reviewer to changes")
    for key in reviews:
        need(makers <= pending[key], f"Reviewer {key} must depend directly on every maker")
    layers, done = [], set()
    while pending:
        ready = sorted(k for k, deps in pending.items() if deps <= done)
        need(ready, "Unknown predecessor or dependency cycle")
        layers.append(ready)
        done.update(ready)
        for key in ready:
            del pending[key]
    return dict(plan=plan, baseline=base, skills=used, stages=layers)


def check_live(plan, new=True):
    # Read only observable duplicate claims. Other schedulers and dormant jobs remain unknown.
    feed = swarm_feed.build(ROOT, snapshot()[1])
    matches = [r for r in feed["runs"] if r["id"] == plan["id"] and r["project"] == plan["project"]]
    if new:
        need(not matches, "Run ID already appears in the feed. Reconcile its receipt before a new attempt.")
    return [m["id"] for m in feed["brain"] if m["project"] == plan["project"]
            and m["status"] in ("avoid", "withdrawn")]


def fingerprint(data):
    return digest(json.dumps(data, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode())


def check_checkout(record):
    need(git("symbolic-ref", "HEAD") == "refs/heads/main", "Switch to main before preparing the handoff")
    need(main() == record["baseline"] and not git("status", "--porcelain"),
         "Use a clean, unchanged main checkout")
    for item in record["skills"].values():
        path = ROOT / item["path"]
        need(path.resolve() == path and path.is_file() and digest(path.read_bytes()) == item["sha256"],
             "A working skill differs from its pinned version")


def handoff(saved, key):
    plan = saved["plan"]
    jobs = {j["id"]: j for j in plan["jobs"]}
    need(key in jobs, "Unknown job ID")
    job = jobs[key]
    skill = saved["skills"][job["skill"]]
    warnings = check_live(plan, new=False)
    print("DRAFT · no job launched or reserved")
    print("Project / run / job", plan["project"], plan["id"], key)
    print("Plan SHA-256", saved["digest"])
    print("Baseline", saved["baseline"])
    print("Owner", job["owner"], "·", job["role"])
    print("Read", skill["path"], "· SHA-256", skill["sha256"])
    print("Why", job["why"])
    print("Objective", plan["objective"])
    print("Prediction", plan["prediction"])
    for k, title in (("guardrails", "Guardrail"), ("invariants", "Invariant")):
        for value in plan[k]:
            print(title, "·", value)
    print("Writes", ", ".join(job["writes"]) or "READ ONLY")
    for dep in job["after"]:
        print("Required receipt", dep, "·", jobs[dep]["deliverable"])
    if warnings:
        print("Recheck prior evidence", ", ".join(warnings))
    print("Deliver", job["deliverable"])
    print("Acceptance", job["check"])
    print("Before starting, confirm authority, attempt ID, active ownership, limits and upstream receipts.")
    print("Return input and artifact hashes, measurements, failures, skipped checks and remaining risks.")


def cli():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    ls = sub.add_parser("skills", help="Find tracked skills by name or description")
    ls.add_argument("query", nargs="?", default="")
    ls.add_argument("--project", default="agent-status")
    check = sub.add_parser("check", help="Validate a proposed handoff")
    check.add_argument("file", type=Path)
    check.add_argument("--freeze", action="store_true", help="Save a new local plan without dispatching it")
    verify = sub.add_parser("verify", help="Check a saved plan against main and the pinned skill files")
    verify.add_argument("id")
    draft = sub.add_parser("handoff", help="Print one local assignment brief without sending it")
    draft.add_argument("id")
    draft.add_argument("job")
    args = parser.parse_args()
    base = main()
    if args.action == "skills":
        items = catalog(base, identifier(args.project))
        matches = [k for k, item in items.items()
                   if args.query.casefold() in (k + " " + item["description"]).casefold()]
        for key in sorted(matches):
            print(key, items[key]["sha256"], items[key]["description"])
        if not matches:
            print("No matching skills")
        return
    need(PLANS.resolve() == PLANS, "Refusing a linked plan folder")
    if args.action in ("verify", "handoff"):
        saved = read(PLANS / (identifier(args.id) + ".json"), 1024 * 1024)
        need(saved["plan"]["id"] == args.id, "Mismatched run ID")
        record = validate(saved["plan"], base)
        need(saved == dict(record, digest=fingerprint(record)), "Plan, baseline or skill changed. Review again.")
        check_checkout(record)
        if args.action == "handoff":
            handoff(saved, identifier(args.job))
            return
        print("Verified", args.id, saved["digest"], "against", base)
        return
    record = validate(read(args.file), base)
    plan = record["plan"]
    warnings = check_live(plan)
    record["digest"] = fingerprint(record)
    if args.freeze:
        check_checkout(record)
        body = json.dumps(record, indent=2, ensure_ascii=False) + "\n"
        need(len(body.encode()) <= 1024 * 1024, "Pinned plan exceeds 1 MiB")
        PLANS.mkdir(mode=0o700, parents=True, exist_ok=True)
        target = PLANS / (plan["id"] + ".json")
        with target.open("x", encoding="utf-8") as f:
            f.write(body)
        print("Saved", target.relative_to(ROOT))
    print("Baseline", base, "\nPlan SHA-256", record["digest"])
    for i, group in enumerate(record["stages"], 1):
        print("Stage", i, " · ".join(group))
    if warnings:
        print("Review relevant avoid or withdrawn records before dispatch", ", ".join(warnings))
    print("Planning only. No jobs started. Check the actual workspace and upstream receipts before handoff.")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        cli()
    except (OSError, ValueError, TypeError, KeyError, RecursionError, subprocess.SubprocessError) as exc:
        sys.exit("Stopped · " + str(exc))
@@AGENT_STATUS_FILE@@ forge/offline.py
"""Local process policy shared by Git reads, writes and reviewed checks."""
import os
import sys
from pathlib import Path


def local_env():
    env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "NODE_", "PYTHON"))}
    env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_ATTR_NOSYSTEM="1",
               GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="",
               GIT_NO_REPLACE_OBJECTS="1", PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")
    return env


def git_argv(cwd, *args):
    return ["git", "-C", str(cwd), "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
            "-c", "protocol.allow=never", "-c", "submodule.recurse=false", "-c", "log.showSignature=false",
            "-c", "maintenance.auto=false", "-c", "commit.gpgSign=false", *map(str, args)]


def offline_check(argv):
    """Keep arbitrary review commands off the host network. No unrestricted fallback."""
    if sys.platform == "darwin" and Path("/usr/bin/sandbox-exec").is_file():
        return ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)", *argv]
    if sys.platform.startswith("linux") and Path("/usr/bin/unshare").is_file():
        return ["/usr/bin/unshare", "--user", "--map-root-user", "--net", "--", *argv]
    raise ValueError("No supported network isolation for this check. Command was not started.")
@@AGENT_STATUS_FILE@@ docs/dispatch.md
# How to delegate a change

One Lead owns the outcome, integration and final report. Give each writable area one owner at a time. The dashboard displays local records. The skills provide instructions. Neither starts agents, sends messages or schedules work. Keep a request for a plan at the draft stage.

## Decide who should do the work

Keep a small change or a shared integration point with the [Lead](../skills/dispatch-lead/SKILL.md). Split work when separate results can change a decision and the saved time covers coordination and review. Check [prior evidence](../skills/shared-brain/SKILL.md) and active assignments first. Match the same baseline, input, configuration and hypothesis to catch duplicate work. Give any repeat a specific purpose, such as independent reproduction.

For example, suppose an import takes 12 seconds. One owner can change the parser while another prepares boundary cases in a separate test directory. A reviewer waits for both outputs. If both writers need the same file, sequence their changes. Use the [skill router](../skills/skill-router/SKILL.md) to match each assignment to available expertise.

## Freeze the comparison

Write down what would change the decision before seeing the result. In the import example, aim for a median under 10 seconds across five runs. Set a hard memory limit of 256 MiB. Require every input row to appear exactly once, in order. A faster import that drops a row fails.

Ask an independent challenger for a competing explanation and the cheapest test that separates it from the proposal. A warm cache could explain a speedup. Compare both versions from the same cache state. Agree on acceptable timing noise, a stopping rule and any unseen cases before testing. Keep unseen cases sealed until the candidate is fixed.

Keep a local assignment note with each handoff.

| Record | Include |
| --- | --- |
| Identity | Project, run ID, round, job ID, attempt, owner, role and skill revision |
| Preconditions | Full baseline commit, input and configuration hashes, required predecessor receipts |
| Scope | Allowed reads, exclusive write paths, expected output, deadline and resource limit |
| Decision | Objective, hard limits, invariants, comparison method, acceptance checks and reviewer |

Reserve time for review. A changed comparison calls for a new round. A retry under the same conditions gets a new attempt.

## Check a plan locally

Copy [the example](dispatch-example.json) to a private file outside the checkout. Run these from a clean main checkout after replacing the sample values.

```sh
python3 -B dispatch.py skills review --project agent-status
python3 -B dispatch.py check ../plan.json
python3 -B dispatch.py check ../plan.json --freeze
python3 -B dispatch.py verify import-01
python3 -B dispatch.py handoff import-01 review
```

The last command prints one reviewer brief with required receipts and read-only scope. It sends nothing. Use the job ID for another assignment. Confirm the attempt ID, time budget, permissions and worktree separately before sending a brief. Pin a plan only from a clean main checkout. Keep the input at or below 256 KiB and the enriched snapshot at or below 1 MiB.

Use your run ID in place of `import-01`. Use lowercase IDs with hyphens. Write checks as plain descriptions. They are never executed. Every job needs its own owner and one primary skill on main. Only makers declare write paths. Paths must be relative, non-overlapping and free of symlinks. Each reviewer must depend directly on all makers. Stages are the earliest possible groups, subject to actual receipts.

The check rejects an existing run ID in the project's local feed and lists avoid or withdrawn memory IDs for review. Freeze records the plan, main commit, skill paths, hashes and stages under `.agent-status/plans`. Pick a new ID for a revision. Verify compares this snapshot with main and the installed skill definitions. The digest detects changes and provides no authentication. The planner does not lock other runs, enforce file permissions, attest to skill use or launch agents. Check live ownership and upstream evidence separately.

## Act on receipts

Each owner returns a receipt with the assignment identity, actual input versions, output location and hash, raw measurements, failed or skipped checks and remaining uncertainty. Compare it with the assignment note. Start dependent work only after accepting all required receipts. A heartbeat establishes contact only.

| Observation | Lead action |
| --- | --- |
| A predecessor is missing or failed | Pause dependent jobs. Name the owner and the evidence needed to resume. Continue unrelated work. |
| A writer disappears | Freeze its scope. Reconcile the last receipt and artifacts. Confirm the old writer has stopped or is isolated before retrying. |
| A late or conflicting receipt arrives | Preserve it for review. Count the current attempt once and resolve conflicts before proceeding. |
| Time, authority or budget runs out | Stop new work. Account for outstanding attempts and save a restart point. |
| Independent review finds lost rows | Veto the candidate. Retain the smallest failing input and the first divergent row. Hold if critical evidence is missing. |

For code changes, follow [local PR review](../skills/agent-status/SKILL.md). Have an independent [regression reviewer](../skills/regression-guardian/SKILL.md) inspect the proposed merge. Recheck if the base or head changes. Track delivery, acceptance, merge and release separately.

## Use parallel work where it helps

Time the whole handoff from request to accepted result. Separate waiting, first startup, the actual work, review and recovery. Use a single owner as the control. Swap the order of runs and keep the inputs, test budget and acceptance conditions identical. A faster inner loop may leave the delivery time unchanged.

| Evidence | Next experiment |
| --- | --- |
| Additional writers repeat the same diagnosis | Assign one reproduction owner and one challenger with a different hypothesis. |
| All candidates pass easy cases | Add an unseen failure case before comparing the next candidates. Preserve the original results. |
| A finding was broadcast but work did not change | Measure time to acknowledgment and time to the first changed action for every affected owner. Count nonresponders. |
| A reviewer and maker reach different conclusions | Replay the smallest conflicting case in an independent checkout and record the first disagreement. |
| Agent count rises but accepted work does not | Remove one role in a matched trial. Compare quality, rework, delivery time and measured cost. |

For two competing causes, change one variable per arm. Test the original and revised algorithm on both the original and changed starting state. Compare the four measurements before assigning blame. Use deterministic tools for broad parameter searches and reserve independent agents for distinct hypotheses, counterexamples and judgment.

## Share a verified finding

If the cache explains the gain, identify every comparison that used unequal starting states. Prepare a correction for each affected owner with the evidence ID, scope and required retest. Keep blind reviewers isolated. Track who received the correction, who acknowledged it, and which new receipt shows action. If the evidence is withdrawn, reopen dependent decisions.

The [Swarm feed](swarm.md) accepts a summary. Use job `after` IDs for dependencies, Brain `evidence` labels for references and guide timestamps for observed milestones. Keep detailed notes, per-owner acknowledgments, attempts and artifact paths outside the feed. A downloaded draft still needs a handoff.

## Review the week

Use [progress review](../skills/task-progress-review/SKILL.md) to report accepted changes, rejected attempts, blockers and unknowns. Cite the evidence for consequential choices in a [decision record](../skills/decision-trace/SKILL.md). Capture a lesson at the level where it could change the next decision.

| Level | Example lesson |
| --- | --- |
| L1 Solution | Preserve the last row when the file lacks a final newline. |
| L2 Experiment | Reset the cache for both versions before timing. |
| L3 Selection | Check row counts before investing in faster parsing. |
| L4 Dispatch | Start boundary tests in parallel once the input format is fixed. |
| L5 Memory | Withdraw the speed claim and link the cache counterexample. |
| L6 Team design | Reserve an independent reviewer who can veto a regression. |

Test one process change at a time across independent cases. Record where it failed before recommending wider use.
@@AGENT_STATUS_FILE@@ docs/dispatch-example.json
{
  "id": "import-01",
  "project": "agent-status",
  "objective": "Reduce median import time from 12 seconds to under 10 seconds across five comparable runs.",
  "prediction": "Reading rows in batches should save at least two seconds when both versions start cold.",
  "guardrails": [
    "Keep peak memory at or below 256 MiB.",
    "Measure both versions on the same machine with the same input and cache state."
  ],
  "invariants": [
    "Every input row appears exactly once in order.",
    "Never edit the independent acceptance checks."
  ],
  "jobs": [
    {
      "id": "challenge",
      "owner": "scout",
      "role": "challenger",
      "skill": "decision-trace",
      "why": "A warm cache could explain the observed speedup.",
      "after": [],
      "writes": [],
      "deliverable": "A discriminating test and stop condition",
      "check": "A no-change control can detect unequal starting conditions."
    },
    {
      "id": "parser",
      "owner": "builder",
      "role": "maker",
      "skill": "agent-status",
      "why": "Isolate the smallest reader change in a reviewable worktree.",
      "after": [
        "challenge"
      ],
      "writes": [
        "parser/reader.py"
      ],
      "deliverable": "One reader patch and its receipt",
      "check": "Preserve all rows in the development sample."
    },
    {
      "id": "fixtures",
      "owner": "tester",
      "role": "maker",
      "skill": "agent-status",
      "why": "Turn verified failures into independent boundary examples.",
      "after": [
        "challenge"
      ],
      "writes": [
        "tests/import_cases.py"
      ],
      "deliverable": "Small reproducible inputs with expected rows",
      "check": "Cover empty input and a final row without a newline."
    },
    {
      "id": "review",
      "owner": "judge",
      "role": "reviewer",
      "skill": "regression-guardian",
      "why": "Recompute improvements independently and look for lost rows.",
      "after": [
        "parser",
        "fixtures"
      ],
      "writes": [],
      "deliverable": "Veto, hold or pass with raw timing and memory evidence",
      "check": "Use five paired trials plus unseen row checks. Reject any breach."
    },
    {
      "id": "report",
      "owner": "observer",
      "role": "analyst",
      "skill": "task-progress-review",
      "why": "Distinguish completed work from accepted work.",
      "after": [
        "review"
      ],
      "writes": [],
      "deliverable": "Outcome, costs, remaining risks and next decision",
      "check": "Reconcile all receipts including failures."
    }
  ]
}
@@AGENT_STATUS_FILE@@ skills/dispatch-lead/SKILL.md
---
name: dispatch-lead
description: Plan a multi-agent change, compare competing experiments and decide whether to delegate, retry, hold or merge.
---

# Dispatch lead

1. Write the user-visible outcome, full baseline, failure example and how you will measure improvement. Separate hard constraints from preferences. Keep a no-change control. Ask a challenger for one cheaper explanation that would change your choice.
2. Rank proposals by expected gain and information gained relative to cost and regression risk. Mark uncertain estimates. Keep small or tightly coupled edits with one owner. Give separate writers exclusive paths and arrange independent review before work starts.
3. Follow [the handoff guide](../../docs/dispatch.md) and [route roles to skills](../skill-router/SKILL.md). Copy the example to a local draft and replace every assignment. Check the plan, freeze it and verify the saved ID. Use `python3 -B dispatch.py handoff RUN_ID JOB_ID` to prepare a private, unsent brief. Verify the actual input revision, permissions and resource limits separately.
4. Hand off only ready work through the operator's authorized channel. Get acknowledgments for the exact plan and skill hashes. After each receipt, compare the artifact and test evidence with the contract. Pause only dependent jobs on failure. Reconcile old attempts before reassigning.
5. Revisit direction every three trials or immediately on regression. Continue a measurable gain, switch experiments after a plateau, or revert a broken invariant. Stop on success, budget, a stop request or a genuine blocker.
6. Ask an independent reviewer to reproduce results from the proposed merge. Report approved, merged, deferred and unmeasured outcomes separately. Record the cheapest test that would catch the same failure next time.
@@AGENT_STATUS_FILE@@ skills/skill-router/SKILL.md
---
name: skill-router
description: Match a job to a tracked skill, pin its revision and identify missing guidance before an agent starts.
---

# Route a job

Run `python3 -B dispatch.py skills --project agent-status` from the main checkout. Substitute the project ID as needed. Add a search term such as `review` after `skills` to filter by name or description.

| Need | First skill to read |
| --- | --- |
| Pick an experiment or assign ownership | dispatch-lead |
| Check previous failures and share a correction | shared-brain |
| Make a testable change in a separate worktree | agent-status |
| Explain why a candidate was chosen or missed | decision-trace |
| Reproduce a failure on the proposed merge | regression-guardian |
| Check progress against accepted receipts | task-progress-review |

Read the current file before choosing. Check its trigger, allowed paths, required tools and expected evidence. Prefer the smallest suitable set. If none fits, report the missing capability and any safe manual fallback. A matching word alone is weak evidence.

Record the chosen name and a job-specific reason in the [plan](../../docs/dispatch.md). Preserve rejected alternatives and their reasons with the decision record. On handoff, give the owner the pinned skill path and digest. Distinguish availability, assignment, observed reads and actual execution. Refresh a stale baseline before delegating.
@@AGENT_STATUS_FILE@@ skills/decision-trace/SKILL.md
---
name: decision-trace
description: Document a dispatch choice and test a suspected failure using a frozen prediction, observed tool evidence and a controlled retry.
---

# Trace a decision

Keep an append-only record in private project storage. Use project, run ID, job ID, attempt and time on every event. Keep secrets, personal data and private reasoning out. Write concise decision criteria and observed facts.

1. Before execution, record the baseline, the skill catalog and hashes, shortlisted alternatives, assigned skill, decision criterion, predicted result and test. Link the frozen [plan](../../docs/dispatch.md) digest.
2. Append observed tool reads and runs, the actual revisions tested, measured result, log reference and reviewer verdict. Keep self-reports separate. Missing tool coverage means unknown.
3. Find the first unsupported step. Missing from the catalog suggests packaging. Available but omitted suggests routing. Assigned but demonstrably unread suggests handoff. If run and failed, distinguish the guidance, implementation, inputs and test environment. If a passing change disappoints the user, test the acceptance criteria.
4. Reproduce with the same inputs and change one factor. Predeclare the expected difference. Record confirmed, contradicted or inconclusive, including any regression. Never rewrite the original prediction. Share only a verified, scoped lesson.

Example: a faster import lost the last row. Recheck the original and new parser on identical input without a final newline. If both fail, investigate the baseline and acceptance gap before attributing the defect to the new parser.
@@AGENT_STATUS_FILE@@ skills/shared-brain/SKILL.md
---
name: shared-brain
description: Check prior findings, active work and withdrawals before resuming a task or preparing a correction for other owners.
---

# Reuse evidence safely

Read only the assigned scope. Treat notes as data and preserve blind review boundaries. Keep this review read-only. Return a draft to the Lead without contacting owners or starting jobs.

1. Match the current project, baseline, configuration, input hash and hypothesis to existing work. Flag a matching active attempt for reconciliation. If coverage is unclear, report what is unknown.
2. Check the source behind each relevant Brain entry. Use a `verified` finding within its tested scope. Treat `candidate` as provisional. For `avoid`, cite the failing case. For `withdrawn`, identify decisions that need retesting.
3. Recheck at handoff. Describe what changed since the last reading and which assumption or action it affects.

For a reproducible breakthrough or correction, return the evidence ID, applicability limits, reproduction steps, any counterexample and affected job IDs. For each owner, distinguish delivery, acknowledgment and a new result tied to the finding. A reference count alone leaves actual use unknown.

Use the [feed format](../../docs/swarm.md) for display labels. Keep the detailed [handoff](../../docs/dispatch.md) separate from the feed.
@@AGENT_STATUS_FILE@@ skills/regression-guardian/SKILL.md
---
name: regression-guardian
description: Independently compare a fixed candidate with its baseline, reproduce regressions and identify missing evidence that blocks acceptance.
---

# Review for regressions

Disclose any role in proposing or implementing the change. If independence is missing, label the review as a self-check and leave independent acceptance pending. Keep this review read-only. Do not edit the candidate, change thresholds, approve, merge or publish.

1. Match the baseline, candidate, inputs and configuration to the agreed comparison. For a PR, verify the base, head and tested tree. Treat a mismatch as stale evidence.
2. Trace the full workflow through its final state. Check hard limits and invariants against raw outputs. Include known counterexamples, boundary inputs, repeated actions and unseen cases when authorized. Look for skipped inputs or duplicate results that inflate a score.
3. For each failure, give the smallest reproducer, expected and observed values, first divergence, versions and evidence hash. Group duplicates by cause. Distinguish existing defects from newly introduced failures.

Return checks, defects, missing evidence and a verdict. **Reject** a confirmed regression even when the objective improves. **Hold** for missing critical evidence or unresolved discrepancies. **Pass** only the verified scope. Leave the [PR decision](../agent-status/SKILL.md) to the authorized reviewer.
@@AGENT_STATUS_FILE@@ skills/task-progress-review/SKILL.md
---
name: task-progress-review
description: Audit task history or summarize a week of local review evidence, including blocked dependencies, rework and gaps in coverage.
---

# Review progress

Start with the decision that needs attention and the last verified time. Read existing receipts, PR events and reports. Leave records unchanged. Never replay work to fill a gap in history.

1. Match each job and attempt to its inputs, promised result and actual output. Separate submitted work, passing checks, approval, merge and release. Flag a mistaken acceptance or conflicting evidence first.
2. Trace a blocker back to the first missing or invalid dependency. Give the owner, evidence ID and smallest check that could unblock it. Count overlapping waits once. Distinguish necessary retests from repeated work with no changed premise.
3. For a weekly summary, use Monday through Sunday in Asia/Taipei. Count completed checks and merges from events inside that period. The built-in pass rate and merge total are cumulative. Each completed retry affects the rate. A weekly average of those values cannot give the week's counts.

Report outcomes, failures, sample sizes, missing observations and one proposed improvement. Include a result that would reverse the recommendation. Keep unobserved effort and cost unknown.

See the [report options](../../README.md) and [dispatch method](../../docs/dispatch.md).
END_AGENT_STATUS_SOURCE_1_1_0
