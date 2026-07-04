#========================================================================
# LAYER 1: BRONZE RAW DATA INGESTION INFRASTRUCTURE (LAMBDA 1)
#========================================================================

# 1. S3 Raw Landing Zone Bucket
resource "aws_s3_bucket" "bofa-test-bucket-raw" {
  bucket = var.aws_bofa_raw_bucket
}



resource "aws_s3_bucket_versioning" "bofa-test-bucket-raw-versioning" {
  bucket = aws_s3_bucket.bofa-test-bucket-raw.id
  versioning_configuration {
    status = "Enabled"
  }
}

# 2. S3 Lifecycle Configuration
resource "aws_s3_bucket_lifecycle_configuration" "bofa-test-bucket-raw-life-cycle" {
  bucket = aws_s3_bucket.bofa-test-bucket-raw.id

  rule {
    id     = "Allow small object transitions"
    status = "Enabled"

    filter {
      object_size_greater_than = 1
    }

    transition {
      days          = 365
      storage_class = "GLACIER_IR"
    }
  }
}

# 3. Lambda Trust Policy Document
data "aws_iam_policy_document" "lambda_assume_role_s3_raw" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"] # FIXED
    }
  }
}

# 4. Lambda IAM Role 
resource "aws_iam_role" "lambda_execution_role_s3_raw" {
  name               = "bofa-kaggle-downloader-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role_s3_raw.json
}

# 5. Lambda Policy Permissions Document
data "aws_iam_policy_document" "lambda_s3_and_logs_raw" {
  statement {
    sid    = "S3WritePermissions"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:PutObjectAcl",

    ]
    resources = [
        aws_s3_bucket.bofa-test-bucket-raw.arn,
      "${aws_s3_bucket.bofa-test-bucket-raw.arn}/*"
    ]
  }

  statement {
    sid    = "CloudWatchLogsPermissions"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["arn:aws:logs:*:*:*"]
  }
}

# 6. IAM Policy Generation
resource "aws_iam_policy" "lambda_policy_raw" {
  name        = "bofa-lambda-s3-write-policy"
  description = "Allow Lambda to write to bofa-test-bucket-raw and log to CloudWatch"
  policy      = data.aws_iam_policy_document.lambda_s3_and_logs_raw.json
}

# 7. Attach Policy to Role
resource "aws_iam_role_policy_attachment" "attach_lambda_policy" {
  role       = aws_iam_role.lambda_execution_role_s3_raw.name
  policy_arn = aws_iam_policy.lambda_policy_raw.arn
}

# 8. Automated Local Code Packaging (Raw Ingestion)
data "archive_file" "lambda_zip_automation" {
  type        = "zip"
  source_file = "${path.module}/../scripts/lambda/handler.py"
  output_path = "${path.module}/raw_handler.zip"
}

# 9. Lambda Function Infrastructure Definition
resource "aws_lambda_function" "lambda_raw_download_function" {
  filename         = data.archive_file.lambda_zip_automation.output_path
  source_code_hash = data.archive_file.lambda_zip_automation.output_base64sha256
  function_name    = "raw-data-downloader"
  role             = aws_iam_role.lambda_execution_role_s3_raw.arn
  handler          = "handler.handler_function"
  runtime          = "python3.12"

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.bofa-test-bucket-raw.id
    }
  }
}

# 10. Scheduled Trigger Rule
resource "aws_cloudwatch_event_rule" "bofa_raw_pipeline_schedule" {
  name                = "bofa-etl-skeleton-schedule"
  description         = "To trigger skeleton etl pipeline"
  schedule_expression = "rate(5 minutes)"
  state               = "ENABLED"
}

# 11. Map Target to Trigger
resource "aws_cloudwatch_event_target" "trigger_lambda" {
  rule      = aws_cloudwatch_event_rule.bofa_raw_pipeline_schedule.name
  target_id = "TriggerBofaETLLambda"
  arn       = aws_lambda_function.lambda_raw_download_function.arn
}

# 12. Grant Target Permissions
resource "aws_lambda_permission" "allow_cloudwatch" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.lambda_raw_download_function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.bofa_raw_pipeline_schedule.arn
}

#========================================================================
# LAYER 2: SILVER CLEANED DATA S3 BUCKET & DATA CLEANING FUNCTION (LAMBDA 2)
#========================================================================

# 13. S3 Silver Optimized Landing Zone Bucket
resource "aws_s3_bucket" "bofa-test-bucket-silver" {
  bucket = var.aws_bofa_silver_bucket
}



resource "aws_s3_bucket_versioning" "bofa-test-bucket-silver-versioned" {
  bucket = aws_s3_bucket.bofa-test-bucket-silver.id
  versioning_configuration {
    status = "Enabled"
    
  }
}
# 14. S3 Lifecycle Configuration
resource "aws_s3_bucket_lifecycle_configuration" "bofa-test-bucket-silver-life-cycle" {
  bucket = aws_s3_bucket.bofa-test-bucket-silver.id

  rule {
    id     = "Allow small object transitions"
    status = "Enabled"

    filter {
      object_size_greater_than = 1
    }

    transition {
      days          = 365
      storage_class = "GLACIER_IR"
    }
  }
}

# 15. Lambda Silver Cleaner Trust Policy Document
data "aws_iam_policy_document" "lambda_assume_role_s3_silver" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"] # FIXED
    }
  }
}

# 16. Lambda Silver Cleaner IAM Role 
resource "aws_iam_role" "lambda_execution_role_s3_silver" {
  name               = "s3-raw-data-cleaning"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role_s3_silver.json
}

# 17. Lambda Silver Cleaner Policy Permissions Document
data "aws_iam_policy_document" "lambda_s3_and_logs_silver" {
  statement {
    sid    = "S3ReadPermissions"
    effect = "Allow"
    actions = [
    "s3:GetObject",
    "s3:ListBucket"
    ]
    resources = [aws_s3_bucket.bofa-test-bucket-raw.arn,
      "${aws_s3_bucket.bofa-test-bucket-raw.arn}/*"
    ]
  }
  statement {
    sid    = "S3WritePermissions"
    effect = "Allow"
    actions = [
    "s3:PutObject",
    "s3:PutObjectAcl"
    ]
    resources = [aws_s3_bucket.bofa-test-bucket-silver.arn,
      "${aws_s3_bucket.bofa-test-bucket-silver.arn}/*"
    ]
  }

  statement {
    sid    = "CloudWatchLogsPermissions"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["arn:aws:logs:*:*:*"]
  }
}

# 18. IAM Policy Generation for Silver Lambda
resource "aws_iam_policy" "lambda_policy_silver" {
  name        = "bofa-lambda-s3-write-policy-silver-lambda"
  description = "Allow Lambda to write to bofa-test-bucket-raw-silver and log to CloudWatch"
  policy      = data.aws_iam_policy_document.lambda_s3_and_logs_silver.json
}

# 19. Attach Policy to Silver Lambda Role
resource "aws_iam_role_policy_attachment" "attach_lambda_policy_silver" {
  role       = aws_iam_role.lambda_execution_role_s3_silver.name
  policy_arn = aws_iam_policy.lambda_policy_silver.arn
}

# 20. Automated Local Code Packaging (Silver Ingestion)
data "archive_file" "lambda_zip_automation_silver" {
  type        = "zip"
  source_file = "${path.module}/../scripts/lambda/handler_silver.py"
  output_path = "${path.module}/silver_handler.zip"
}

# 21. Lambda Function Infrastructure Definition (Silver Cleaner Lambda)
resource "aws_lambda_function" "lambda_raw_to_silver_cleaner_function" {
  filename         = data.archive_file.lambda_zip_automation_silver.output_path
  source_code_hash = data.archive_file.lambda_zip_automation_silver.output_base64sha256
  function_name    = "raw-to-silver-cleaner"
  role             = aws_iam_role.lambda_execution_role_s3_silver.arn
  handler          = "handler_silver.cleaner_handler_function"
  runtime          = "python3.12"

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.bofa-test-bucket-silver.id
    }
  }
}

# 22. Scheduled Trigger Rule for Silver Lambda
resource "aws_cloudwatch_event_rule" "bofa_silver_pipeline_schedule" {
  name                = "bofa-etl-silver-skeleton-schedule"
  description         = "To trigger skeleton etl silver pipeline"
  schedule_expression = "rate(5 minutes)"
  state               = "ENABLED"
}

# 23. Map Target to Trigger for Silver Lambda
resource "aws_cloudwatch_event_target" "trigger_lambda_silver" {
  rule      = aws_cloudwatch_event_rule.bofa_silver_pipeline_schedule.name
  target_id = "TriggerBofaETLLambdaSilver"
  arn       = aws_lambda_function.lambda_raw_to_silver_cleaner_function.arn
}

# 24. Grant Target Permissions for Silver Lambda
resource "aws_lambda_permission" "allow_cloudwatch_silver" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.lambda_raw_to_silver_cleaner_function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.bofa_silver_pipeline_schedule.arn
}

#========================================================================
# LAYER 3: AWS GLUE DISTRIBUTED PYSPARK ETL ENGINE (SPARK PIPELINE)
#========================================================================

# 25. Glue Service Trust Identity
resource "aws_iam_role" "glue_service_role" {
  name = "glue_service_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" } # FIXED
      Action    = "sts:AssumeRole"
    }]
  })
}

# 26. Custom S3 and CloudWatch Mapping Policy for Spark Cluster
resource "aws_iam_policy" "glue_policy" {
  name        = "glue-job-policy"
  description = "Custom policy for Glue job access"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]
        Resource = [
          "arn:aws:s3:::${var.aws_bofa_raw_bucket}",
          "arn:aws:s3:::${var.aws_bofa_raw_bucket}/*",
          "arn:aws:s3:::${var.aws_bofa_silver_bucket}",
          "arn:aws:s3:::${var.aws_bofa_silver_bucket}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = [
          "arn:aws:logs:*:*:*"
        ]
      }
    ]
  })
}

# 27. Attach Custom S3 Data Access Policy to Glue
resource "aws_iam_role_policy_attachment" "glue_role_attach" {
  role       = aws_iam_role.glue_service_role.name
  policy_arn = aws_iam_policy.glue_policy.arn
}

