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
    set -euxo pipefail
    dnf install -y docker
    systemctl enable --now docker
    aws ecr get-login-password --region ${data.aws_region.current.region} | docker login --username AWS --password-stdin ${split("/", data.aws_ecr_repository.app.repository_url)[0]}
    docker run -d --name link2me --restart unless-stopped -p ${var.app_port}:${var.app_port} -e SITE_URL=http://${aws_lb.main.dns_name} ${data.aws_ecr_repository.app.repository_url}:${var.image_tag}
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
    version = "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 66
    }
  }
}
