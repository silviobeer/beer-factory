# Approve the inputs

Read the approved concept, PRDs, architecture, associated migration design and relevant discovery artifacts under the selected project. Verify the delivery track, independent review evidence and current revisions. Check project dependencies and unresolved questions. A missing artifact, open prerequisite, unresolved blocking decision or unavailable required check stops planning.

The supervisor checks the structural gates (`concept`, `prds`, `architecture`, dependencies and open findings) deterministically when sealing `--approve DIGEST`, relying on the upstream cross-reviews completed before Step 4. Leave the following decisions to the user session.

Present the user with the scope, alternatives rejected, affected repositories, important risks and outstanding trade-offs. Ask for a decision on each disputed point. Identify the owner, agreed change and affected artifacts. Return changes to the producing skill and repeat its checks and independent review. Never amend a generated handoff package.

Run `factory dev next PROJ-<X>-<theme>` again and compare its digest to the reviewed inputs. If anything changed, repeat review. Ask the user to approve those exact inputs for planning and subsequent execution subject to verification. Record approval only through the supervisor's `--approve DIGEST`. Refusal or silence leaves the checkpoint open. Approval grants no merge authority.
