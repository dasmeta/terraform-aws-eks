# ADOT collector priority work

Follow the repository constitution and specs/009-adot-collector-priority/{spec,plan,tasks}.md.

Verify with `terraform -chdir=modules/adot init -backend=false`, `terraform -chdir=modules/adot validate`, and `terraform -chdir=modules/adot test`. Keep collector configuration intact and require the supporting chart release before adoption.
