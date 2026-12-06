# Test evidence checklist (screenshots for the report)
1. `terraform apply` output + `terraform output`
2. `puppet agent -t` on web01 (first run), then `puppet cert list`/server log showing 5 agents
3. Browser refresh alternating `web01`/`web02` (X-Served-By header or page text)
4. HAProxy stats page: both servers green, then web01 red during the stop-nginx test
5. Nagios Hosts/Services: SOFT CRITICAL → HARD CRITICAL → OK; `HAProxy Cluster` WARNING
6. `make update APP_VERSION=1.1` log showing drain → update → enable per node
7. `tests/results/results.csv`
8. Bad-deploy run log (`/tmp/infraforge_bad_deploy.log`) showing rollback
