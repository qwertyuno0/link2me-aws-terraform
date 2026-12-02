resource "aws_launch_template" "app" {
  name_prefix   = "${var.name}-"
  image_id      = data.aws_ssm_parameter.al2023.value
  instance_type = var.instance_type

  iam_instance_profile {
    name = aws_iam_instance_profile.app.name
  }


  vpc_security_group_ids = [var.app_sg_id]

  metadata_options {
    http_tokens = "required"
  }


  user_data = base64encode(<<-EOT
        #!/bin/bash
            set -euo pipefail
                dnf install -y docker
                    systemctl enable --now docker
                        aws ecr get-login-password --region ${data.aws_region.current.region} | docker login --username AWS --password-stdin ${split("/", data.aws_ecr_repository.app.repository_url)[0]}
                            DATABASE_URL=$(aws ssm get-parameter --name ${var.ssm_prefix}/DATABASE_URL --with-decryption --region ${data.aws_region.current.region} --query Parameter.Value --output text)
                                REDIS_URL=$(aws ssm get-parameter --name ${var.ssm_prefix}/REDIS_URL --region ${data.aws_region.current.region} --query Parameter.Value --output text)

                                    # Create or update the tables. Safe to run on every boot: applied migrations are skipped.
                                        MIGRATE_URL="$(echo "$DATABASE_URL" | sed 's/?.*//')?sslmode=require&sslaccept=accept_invalid_certs"
                                           n=0
                                               until docker run --rm -e DATABASE_URL="$MIGRATE_URL" ${data.aws_ecr_repository.app.repository_url}:${var.migrate_image_tag} npx prisma migrate deploy; do
                                                     n=$((n+1))
                                                           [ $n -ge 8 ] && exit 1
                                                                 sleep 15
                                                                     done

                                                                         docker run -d --name link2me --restart unless-stopped -p ${var.app_port}:${var.app_port} -e SITE_URL=http://${aws_lb.main.dns_name} -e DATABASE_URL="$DATABASE_URL" -e REDIS_URL="$REDIS_URL" ${data.aws_ecr_repository.app.repository_url}:${var.image_tag}
                                                                           EOT
  )

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.name}-app" }
  }
}

resource "aws_autoscaling_group" "app" {
  name                      = "${var.name}-asg"
  min_size                  = var.instance_count
  max_size                  = var.instance_count + 1
  desired_capacity          = var.instance_count
  vpc_zone_identifier       = var.public_subnet_ids
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 180

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 66
    }
  }
    depends_on = [aws_iam_role_policy.read_app_config]
}
