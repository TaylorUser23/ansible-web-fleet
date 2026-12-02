# Ansible Web Fleet

Deploy one static website to **8 servers** with a single command, roll out new
versions **two servers at a time**, and prove it worked with an automated check
that counts which servers the load balancer actually uses.

- **Terraform** builds the infrastructure: VPC, security groups, 8 EC2 instances and an Application Load Balancer.
- **Ansible** configures what runs on them: nginx, the site, health checks.
- A **local Docker lab** runs the exact same playbook against 8 containers for free, and CI does that on every push.

![The deployed page, served by web-02](docs/screenshot.png)

## Architecture

```mermaid
flowchart LR
    you([Browser]) -->|"HTTP :80"| alb[Application Load Balancer]
    subgraph vpc ["VPC 10.42.0.0/16"]
        alb --> az1["us-east-1a<br/>web-01, 03, 05, 07"]
        alb --> az2["us-east-1b<br/>web-02, 04, 06, 08"]
    end
    ctl["Ansible control node<br/>(your laptop)"] -->|"EC2 API: who exists?"| api[("aws_ec2 inventory")]
    ctl -->|"SSH :22, your IP only"| az1
    ctl -->|"SSH :22, your IP only"| az2
```

## What this demonstrates

| Skill | Where |
|---|---|
| Dynamic inventory: Ansible asks the EC2 API what exists, with no host list to maintain | `ansible/inventories/aws/aws_ec2.yml` |
| A reusable role that works on Amazon Linux **and** Ubuntu | `ansible/roles/webserver/` |
| Rolling deploys (`serial: 25%`) that **stop on the first failure** (`max_fail_percentage: 0`) | `ansible/site.yml` |
| Config validated with `nginx -t` **before** it replaces the live file | `roles/webserver/tasks/main.yml` |
| Reload instead of restart through handlers, so no dropped connections | `roles/webserver/handlers/main.yml` |
| Idempotency: a second run changes nothing, and CI fails if it does | `.github/workflows/ci.yml` |
| Post-deploy verification instead of hoping | `ansible/verify.yml` |
| Least-privilege networking: servers take HTTP only from the ALB and SSH only from your IP | `terraform/main.tf` |
| Hardening: IMDSv2 required, encrypted volumes, `server_tokens off`, security headers | `terraform/main.tf`, `nginx.conf.j2` |
| `ansible-lint` passing on the strictest (`production`) profile | `make lint` |

## Quick start: local lab (free, about 2 minutes)

Needs Docker Desktop and Python 3.

```bash
make setup        # Ansible, ansible-lint, collections
make lab-up       # 8 bare Ubuntu containers + an nginx load balancer
make lab-deploy   # Ansible configures all 8
make lab-verify   # checks every server and counts load balancer hits
```

Open <http://localhost:8080> and refresh: the server name changes.
Each server is also reachable directly on ports 8081 to 8088.

```bash
make lab-down
```

## Deploy to AWS

Needs AWS credentials (`aws configure`), Terraform, and an SSH key at `~/.ssh/id_ed25519`
(create one with `ssh-keygen -t ed25519` if you don't have it).

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# set my_ip_cidr to your IP:  echo "$(curl -s https://checkip.amazonaws.com)/32"

make up        # ~3 min: VPC, 8 x t3.micro, ALB
make deploy    # ~2 min: Ansible configures all 8 servers
make verify    # every server checked, 24 requests through the ALB
```

`terraform -chdir=terraform output alb_url` gives the site URL.

> **Cost:** roughly $0.15/hour while it's up (8 × t3.micro, 8 public IPv4
> addresses, 1 ALB, at us-east-1 on-demand prices). **Run `make down` when you're done.**

## The demo: a rolling release

This is the part worth showing someone. Bump the version and watch it roll out:

```bash
make release VERSION=v1.1.0
```

Ansible updates `web-01` and `web-02`, confirms both answer on `/health`, then
moves to the next pair. Only the two page files change, and nginx isn't
restarted. If any server in a batch fails, the rollout stops and the other six
keep serving the old version.

Useful one-liners while it runs:

```bash
# Which server answered?
curl -sI http://<alb-dns>/ | grep X-Served-By

# What release is each server on?
cd ansible && ansible web -m uri -a "url=http://127.0.0.1/version.json return_content=true" | grep release

# Target one availability zone only
cd ansible && ansible-playbook site.yml --limit az_us_east_1a
```

## Project layout

```
.
├── Makefile                      # every command you need
├── terraform/                    # VPC, SGs, 8 EC2, ALB
├── ansible/
│   ├── ansible.cfg
│   ├── site.yml                  # deploy (rolling)
│   ├── verify.yml                # prove it worked
│   ├── group_vars/all.yml        # the one file to edit: release, title, links
│   ├── inventories/
│   │   ├── aws/aws_ec2.yml       # dynamic inventory from EC2 tags
│   │   └── local/hosts.yml       # 8 Docker containers
│   └── roles/webserver/          # nginx + site, Amazon Linux or Ubuntu
├── local-lab/                    # docker compose: 8 servers + load balancer
└── .github/workflows/ci.yml      # lint, terraform validate, real deploy + idempotency check
```

## Problems I hit (and fixed)

**The rollout stopped after the first two servers.** In containers without
systemd, the role started nginx only if `/run/nginx.pid` didn't exist. The
Ubuntu package leaves an *empty* pid file behind, so the start was skipped, the
reload handler failed, and `max_fail_percentage: 0` halted the deploy before it
reached web-03. The safety net worked as designed. The fix checks that the pid
in the file is a live process (`kill -0`) instead of only checking that the file
exists.

**The second run wasn't idempotent.** The page shows each server's private IP
from Ansible facts. On bare Ubuntu images the first run had no IP, because the
`ip` command (iproute2) isn't installed yet, so the page said `n/a`. Something
installed it during the run, and the second run re-templated the page with the
real IP. The fix installs iproute2 in the bootstrap step. On EC2 this never
showed up, because Amazon Linux ships with it. The CI idempotency check exists
to catch this kind of bug.

## Ideas for a v2

- Deregister each server from the target group during its batch, for strictly zero-downtime deploys
- HTTPS on the ALB with an ACM certificate and a Route 53 record
- Private subnets + SSM Session Manager instead of public IPs and SSH
- Molecule tests for the role
- Ansible Vault for any secrets the site grows into
