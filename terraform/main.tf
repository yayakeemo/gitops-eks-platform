terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-2"
}

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support = true
  
  tags = {
    Name = "gitops-vpc"
  }
}

resource "aws_subnet" "main" {
  vpc_id = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"
  availability_zone = "us-east-2a"
  map_public_ip_on_launch = true

  tags = {
    Name = "gitops-subnet"
  }
}

resource "aws_subnet" "secondary" {
  vpc_id = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"
  availability_zone = "us-east-2b"
  map_public_ip_on_launch = true

  tags = {
    Name = "gitops-subnet-secondary"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  
  tags = {
    Name = "gitops-igw"
  }
}

resource "aws_route_table" "main" {
  vpc_id = aws_vpc.main.id
  
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
}

  tags = {
    Name = "gitops-route-table"
  }
}

resource "aws_route_table_association" "main" {
  subnet_id = aws_subnet.main.id
  route_table_id = aws_route_table.main.id
}

resource "aws_ecr_repository" "gitops" {
  name = "gitops-eks-platform"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
  
  tags = {
    Name = "gitops-ecr"
  }
  
}

output "repository_url" {
    value = aws_ecr_repository.gitops.repository_url
    description = "The URL of the ECR repository"
}

data "aws_iam_policy_document" "eks_trust" {
  statement {
    effect = "Allow"
    principals {
      type = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
    actions = [
      "sts:AssumeRole"
    ]
  }
}

resource "aws_iam_role" "eks_role" {
  name = "gitops-eks-cluster-role"
  assume_role_policy = data.aws_iam_policy_document.eks_trust.json
}

resource "aws_iam_role_policy_attachment" "eks_cluster"{
  role = aws_iam_role.eks_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_s3_bucket" "terraform_state"{
  bucket = "gitops-eks-platform-${data.aws_caller_identity.current.account_id}"

  tags = {
    Name = "gitops-terraform-state"
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  versioning_configuration {
    status = "Enabled"
  }
}

data "aws_caller_identity" "current" {}

resource "aws_budgets_budget" "gitops" {
  name              = "gitops-monthly-budget"
  budget_type       = "COST"
  limit_amount      = "15"
  limit_unit        = "USD"
  time_unit         = "MONTHLY"
  time_period_start = "2026-11-01_00:00"

  cost_filter {
    name = "Service"
    values = ["EC2", "EKS", "S3", "ECS", "NAT Gateway", "Data Transfer"]
  }

  notification {
    comparison_operator = "GREATER_THAN"
    threshold           = 80
    threshold_type      = "PERCENTAGE"
    notification_type   = "FORECASTED"
    subscriber_email_addresses = ["yahiahussein2001@gmail.com"]
  }

  tags = {
    Name = "gitops-budget"
  }
}

# Security group for EKS cluster
resource "aws_security_group" "eks_cluster" {
  name_prefix = "gitops-eks-"
  vpc_id = aws_vpc.main.id
  description = "Security group for EKS cluster"

  #Allow nodes to communicate to Cluster API
  #Allow inbound traffic from the VPC CIDR block to the EKS cluster on port 443 (HTTPS)
  #The kitchen door that lets the manager walk in and give orders to chefs
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"] #from the VPC CIDR block
    }
  
  #Allow cluster to communicate with nodes
  #The loading dock that lets chefs go out to get ingredients, talk to suppliers, etc.
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1" #All protocols
    cidr_blocks = ["0.0.0.0/0"]
  }
}

#IAM role for EKS worker nodes
data "aws_iam_policy_document" "node_trust" {
  statement {
    effect = "Allow"
    principals {
      type = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "node_role" {
  name = "gitops-eks-node-role"
  assume_role_policy = data.aws_iam_policy_document.node_trust.json
}

resource "aws_iam_role_policy_attachment" "node_policy" {
  role       = aws_iam_role.node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "cni_policy" {
  role       = aws_iam_role.node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "registry_policy" {
  role = aws_iam_role.node_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_eks_cluster" "gitops" {
  name = "gitops-cluster"
  role_arn = aws_iam_role.eks_role.arn
  version = "1.31"

  vpc_config {
    subnet_ids = [aws_subnet.main.id, aws_subnet.secondary.id]
    security_group_ids = [aws_security_group.eks_cluster.id]
  }

  tags = {
    Name = "gitops-eks-cluster"
  }

  depends_on = [ aws_iam_role_policy_attachment.eks_cluster ]
}

resource "aws_eks_node_group" "main" {
  cluster_name = aws_eks_cluster.gitops.name
  node_group_name = "gitops-node-group"
  node_role_arn = aws_iam_role.node_role.arn
  subnet_ids = [aws_subnet.main.id]

  scaling_config {
    desired_size = 2
    min_size = 1
    max_size = 4
  }

  instance_types = ["t3.medium"]

  tags = {
    Name = "gitops-node-group"
  }

  depends_on = [ 
    aws_iam_role_policy_attachment.node_policy,
    aws_iam_role_policy_attachment.registry_policy,
    aws_iam_role_policy_attachment.cni_policy
   ]
}