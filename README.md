# Link2me on AWS: Production-Style Deployment with Terraform, Docker and GitHub Actions

![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-ap--south--1-FF9900?logo=amazonaws&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Multi--stage-2496ED?logo=docker&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-OIDC-2088FF?logo=githubactions&logoColor=white)

A complete DevOps setup for **Link2me**, a URL shortener built with Next.js, PostgreSQL, Prisma and Redis. The whole infrastructure is written in Terraform, the app ships as a Docker image through Amazon ECR, and a GitHub Actions release pipeline rolls it out across an Auto Scaling Group of three EC2 instances behind an Application Load Balancer, with CloudWatch and SNS watching over it.

> **Credits and scope**
> The Link2me application (frontend, backend, database design) was built by my friend. This repository contains **only my DevOps work**: the Dockerfile and Compose setup, all Terraform, the CI/CD pipeline, monitoring and the helper scripts. The application source is not part of this repo.

---

## Table of Contents

1. [What this project does](#what-this-project-does)
2. [Architecture](#architecture)
3. [AWS services used](#aws-services-used)
4. [Repository structure](#repository-structure)
5. [Dockerizing the app](#dockerizing-the-app)
6. [Terraform design](#terraform-design)
7. [CI/CD pipeline](#cicd-pipeline)
8. [Monitoring and alerting](#monitoring-and-alerting)
9. [How to run it](#how-to-run-it)
10. [Release and rollback](#release-and-rollback)
11. [Problems I hit and how I solved them](#problems-i-hit-and-how-i-solved-them)
12. [Cost and cleanup](#cost-and-cleanup)
13. [What I learned](#what-i-learned)
14. [Future improvements](#future-improvements)

---

## What this project does

- Runs the Link2me app on an **Auto Scaling Group of 3 EC2 instances** behind an **Application Load Balancer**
- Stores data in **RDS PostgreSQL** and caches/rate-limits with **ElastiCache Redis**, both in private subnets
- Builds the app as a small **multi-stage Docker image** and stores it in **Amazon ECR**
- Creates every AWS resource (44 in total) with **Terraform** (modules, remote state in S3)
- Releases new image versions through a **GitHub Actions workflow** that authenticates with **OIDC** (no AWS keys stored anywhere)
- Verifies each release with an ECR scan gate, a rolling instance replacement and a smoke test
- Supports **rollback** by re-running the release with an older image tag
- Sends **email alerts** through CloudWatch alarms and SNS, and has a CloudWatch dashboard
- Can be destroyed and rebuilt **from scratch with no manual steps** (`scripts/up.sh` and `scripts/down.sh`)

![Final working app behind the ALB](docs/images/01-app-live.png)

---

## Architecture

```mermaid
flowchart TB
    User([User]) --> ALB[Application Load Balancer]

    subgraph VPC[VPC - ap-south-1]
        subgraph Public[Public subnets]
            ALB
        end
        subgraph Private[Private subnets]
            subgraph ASG[Auto Scaling Group]
                EC2A[EC2 #1<br/>Link2me container]
                EC2B[EC2 #2<br/>Link2me container]
                EC2C[EC2 #3<br/>Link2me container]
            end
            RDS[(RDS PostgreSQL)]
            REDIS[(ElastiCache Redis)]
        end
    end

    ALB --> EC2A & EC2B & EC2C
    EC2A & EC2B & EC2C --> RDS
    EC2A & EC2B & EC2C --> REDIS

    ECR[(Amazon ECR)] -. pull image .-> EC2A & EC2B & EC2C
    SSM[SSM Parameter Store<br/>image tag] -. read tag .-> EC2A & EC2B & EC2C

    GH[GitHub Actions<br/>Release workflow] -- OIDC --> AWS[(AWS IAM role)]
    GH -- update tag + rolling replacement --> SSM
    GH -- verify and scan --> ECR

    CW[CloudWatch alarms + dashboard] --> SNS[SNS topic] --> Mail([Email alert])
```

![Architecture diagram](docs/images/02-architecture.png)

**Request flow:** the user hits the ALB, the ALB forwards to a healthy EC2 instance, the app container reads and writes PostgreSQL and uses Redis, and the response goes back through the ALB.

**Deploy flow:** I build and push a versioned image to ECR from my laptop, then trigger the Release workflow with that tag. The workflow validates the tag, checks the images in ECR, runs the scan gate, updates the tag in SSM, replaces the instances one by one through the Auto Scaling Group and finishes with a smoke test.

---

## AWS services used

| Service | Purpose |
|---|---|
| **VPC, subnets, route tables, IGW** | Network with public and private tiers |
| **Application Load Balancer** | Entry point, health checks, traffic spread across 3 instances |
| **Auto Scaling Group** | Keeps 3 instances running and replaces them one by one during a release |
| **EC2** | Runs the Link2me container |
| **RDS PostgreSQL** | Main database, in private subnets |
| **ElastiCache Redis** | Cache and rate limiting, in private subnets |
| **ECR** | Private registry for the app image, with scan on push |
| **SSM Parameter Store** | Holds the current image tag and the app configuration (database and Redis URLs) |
| **IAM + OIDC** | Role for GitHub Actions and instance roles, no static keys |
| **S3** | Terraform remote state bucket |
| **CloudWatch** | 6 alarms and 1 dashboard |
| **SNS** | Email notifications for alarms |

---

## Repository structure

> Adjust this tree to match your final folders.

```
link2me-aws-terraform/
├── bootstrap/                 # ECR repo, S3 state bucket, GitHub OIDC role
├── environments/
│   └── dev/                   # Root module that wires everything together
├── modules/
│   ├── network/               # VPC, subnets, routing, security groups
│   ├── compute/               # ALB, target group, launch template, ASG, IAM
│   ├── database/              # RDS PostgreSQL, ElastiCache Redis
│   └── monitoring/            # SNS, CloudWatch alarms, dashboard
├── docker/
│   ├── Dockerfile             # Multi-stage build
│   └── docker-compose.yml     # Local full stack
├── scripts/
│   ├── up.sh                  # Build infra, push images, bring everything up
│   └── down.sh                # Destroy everything
├── .github/workflows/
│   ├── validate.yml           # fmt, validate on every push and PR
│   └── release.yml            # Deploy an image tag from ECR
├── docs/images/               # Screenshots used in this README
└── README.md
```

---

## Dockerizing the app

### Multi-stage Dockerfile

The image is built in three stages (`deps`, `builder`, `runner`) using Next.js **standalone output**, so the final image only carries what is needed to run the app. The final image is about **340 MB**.

| Stage | What it does |
|---|---|
| `deps` | Installs dependencies only |
| `builder` | Generates the Prisma client and builds the Next.js app |
| `runner` | Copies the standalone output, runs as a small production image |

### Local stack with Docker Compose

Compose starts **postgres** and **redis**, runs a one-shot **migrate** container (Prisma migrations) that exits when it is done, and then starts the **app**. After startup, three containers stay running: the app, PostgreSQL and Redis.

```bash
docker compose up --build
docker compose ps
```

![Local stack running with Docker Compose](docs/images/03-docker-compose.png)

### Runtime `SITE_URL`

Short links were being generated with `0.0.0.0` in them because the base URL was resolved at build time. The route now reads a **runtime `SITE_URL` environment variable** first, so the same image works on localhost, behind the ALB and on the real domain without a rebuild.

---

## Terraform design

### Remote state and bootstrap

A separate `bootstrap` stack creates what everything else depends on:

- ECR repository `link2me`
- S3 bucket for Terraform state (`ap-south-1`)
- GitHub OIDC role for the pipeline (reuses the account's existing GitHub OIDC provider)

The main stack in `environments/dev` then stores its state in that bucket.

### Modules

| Module | Creates |
|---|---|
| `network` | VPC, public and private subnets, route tables, internet gateway, security groups |
| `compute` | ALB, target group, listener, launch template, Auto Scaling Group, IAM instance role |
| `database` | RDS PostgreSQL, ElastiCache Redis, subnet groups, SSM parameters for the connection URLs |
| `monitoring` | SNS topic and email subscription, 6 CloudWatch alarms, dashboard |

A single `terraform apply` creates **44 resources** from scratch.

### Migrations on boot

Database migrations run automatically when the server boots, so a brand new environment needs no manual database step.

![Terraform apply output](docs/images/10-migrations.png)

---

## CI/CD pipeline

The pipeline uses **GitHub Actions with OIDC**. GitHub proves its identity to AWS and receives short-lived credentials, so there are no access keys in the repo or in secrets. Only the role ARN is stored, as the `AWS_ROLE_ARN` secret.

### Design decision: deploy images, not source

The app source lives in a private repo owned by my friend, so the pipeline does **not** check out or build the app. I build and push the Docker image to ECR myself, and the pipeline only **verifies, releases and rolls out** that image. This keeps the app code out of this repo and gives a clean separation between building an artifact and releasing it.

### Workflows

#### 1. Validate (`validate.yml`)

Runs on every push and pull request: Terraform format check and validate.

#### 2. Release (`release.yml`, manual trigger)

Triggered with `workflow_dispatch`, taking the image tag as input.

```
Validate the tags
        ↓
Log in to AWS (OIDC, no stored keys)
        ↓
Check that both images are in ECR
        ↓
Security gate (ECR scan: no critical findings)
        ↓
Set the version the servers will use (SSM)
        ↓
Start the rolling replacement
        ↓
Wait for the rollout (about 15 minutes)
        ↓
Smoke test
```

| Step | Why it exists |
|---|---|
| **Validate the tags** | Rejects a bad or empty tag before anything touches AWS |
| **Log in to AWS (OIDC)** | Short-lived credentials, no stored keys |
| **Check that both images are in ECR** | Fails early on a typo in the tag instead of breaking running instances |
| **Security gate** | Blocks a release if the ECR scan finds critical vulnerabilities |
| **Set the version in SSM** | Single source of truth for which version the servers should run |
| **Rolling replacement** | The Auto Scaling Group replaces instances one at a time, so the site stays up |
| **Wait for the rollout** | Takes about 15 minutes, because each new instance has to boot and pass health checks |
| **Smoke test** | Confirms the site answers through the ALB before the run is marked green |

![Release workflow run](docs/images/05-release-workflow.png)

### OIDC trust policy

The IAM role only trusts this repository. GitHub's token `sub` claim has to match the role's trust policy, which is why the policy uses GitHub's owner/repo-ID format (see the problems section below).

---

## Monitoring and alerting

The `monitoring` module creates an SNS topic with an email subscription, six CloudWatch alarms and a dashboard.

| Alarm | Fires when |
|---|---|
| `link2me-dev-alb-5xx` | The ALB or targets return 5xx errors |
| `link2me-dev-ec2-cpu-high` | App server CPU is too high |
| `link2me-dev-rds-cpu-high` | Database CPU is too high |
| `link2me-dev-rds-storage-low` | RDS free storage is running low |
| `link2me-dev-redis-cpu-high` | Redis CPU is too high |
| `link2me-dev-unhealthy-hosts` | At least one server fails its health check |

The dashboard (`link2me-dev-overview`) shows requests and errors, healthy vs unhealthy servers, response time, app server CPU, database CPU, database free storage, Redis CPU and the status of all six alarms.

![CloudWatch dashboard: metrics](docs/images/06a-dashboard-metrics.png)
![CloudWatch dashboard: alarm status](docs/images/06b-dashboard-alarms.png)

### Alerts in action

The unhealthy-host alarm fired on its own while the new servers were booting and not yet passing their health checks. It cleared back to OK once they were healthy. The email notifications for both state changes arrived through SNS.

![ALARM email](docs/images/07a-alarm-email.png)
![OK email](docs/images/07b-ok-email.png)

---

## How to run it

### Prerequisites

- AWS account and AWS CLI configured
- Terraform installed
- Docker (WSL2 or Linux)
- A Link2me image built from the app source (the app repo is private)

### Bring everything up

```bash
git clone https://github.com/qwertyuno0/link2me-aws-terraform.git
cd link2me-aws-terraform

# Edit the variables first (alert email, region, etc.)
./scripts/up.sh
```

`up.sh` creates the bootstrap stack (ECR and state bucket), pushes the images, applies the `dev` environment and prints the ALB URL. Wait about 5 minutes for the servers to boot, then open the URL.

![up.sh creating the full environment](docs/images/08-up-script.png)


### Tear everything down

```bash
./scripts/down.sh
```

![up.sh output with the ALB URL](docs/images/11-down-script.png)

---

## Release and rollback

### Release a new version

1. Build and push the image to ECR from your machine:

   ```bash
   docker build -t link2me:v3 .
   docker tag link2me:v3 <account-id>.dkr.ecr.ap-south-1.amazonaws.com/link2me:v3
   docker push <account-id>.dkr.ecr.ap-south-1.amazonaws.com/link2me:v3
   ```

2. Open **Actions → Release → Run workflow**.
3. Enter the tag (for example `v3`) and run it.
4. Wait about 15 minutes for the rolling replacement and the smoke test to pass.

### Roll back

Run the same workflow again with an **older tag**. I tested this by releasing `v2-single` after `v3`: the instances were replaced one by one, all 3 came back healthy and the site worked.

![Rollback test](docs/images/09-rollback-test.png)

---

## Problems I hit and how I solved them

| Problem | Cause | Fix |
|---|---|---|
| Short links contained `0.0.0.0` | Base URL was taken from the server bind address | Read a runtime `SITE_URL` env var first |
| "Redis is unavailable" on AWS | Redis did not exist yet in the first deployment | Added the `database` module (ElastiCache in private subnets) |
| Fresh environment needed manual DB setup | Migrations were a separate step | Migrations now run on server boot |
| OIDC login failed in GitHub Actions | The role's trust policy `sub` did not match the token | Updated the `sub` to GitHub's owner/repo-ID format |
| ECR scan gate could not scan an image | The tag pointed to an **OCI image index**, which ECR cannot scan | Copied a plain single-platform image and tagged it `v2-single` |
| Rebuilds needed manual steps | Several one-off commands | Wrapped everything in `up.sh` and `down.sh` and proved it with a destroy-and-rebuild test |

---

## Cost and cleanup

This project runs on AWS credits and is **not meant to stay running**. The ALB, RDS, ElastiCache and 3 EC2 instances all cost money while up.

- Build, test, take screenshots, then run `./scripts/down.sh`
- The destroy-and-rebuild test proved the whole stack comes back with one command, so there is no reason to keep it running

---

## What I learned

- Structuring Terraform into reusable modules with a bootstrap stack and remote state
- Why OIDC is better than storing AWS keys, and how trust policy conditions really work
- Building small, multi-stage Docker images for Next.js
- Designing a release pipeline around an **artifact** (the image) instead of source code
- Gating releases with scans and smoke tests, and making rollback a normal operation
- Using an Auto Scaling Group instance refresh for zero-downtime rollouts
- Writing alarms and watching them fire on a real event instead of assuming they work
- Making infrastructure rebuildable from scratch with no manual steps

---

## Future improvements

- Terraform plan/apply in GitHub Actions with a manual approval step
- HTTPS with ACM and Route 53 on the real domain
- Scaling policies for the Auto Scaling Group based on CPU or request load
- Secrets in AWS Secrets Manager instead of SSM String parameters
- Container-level logs shipped to CloudWatch Logs

---

## Acknowledgements

- **Link2me application:** built by my friend, used here with permission as the workload for this DevOps project.
- **Author:** [Raj Vardhan](https://www.linkedin.com/in/rajvardhan2004)
