import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job

# 1. Initialize the Mandatory Enterprise Glue & Spark Contexts
# These objects tell AWS how to coordinate the distributed server cluster workers.
args = getResolvedOptions(sys.argv, ['JOB_NAME'])
sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session

job = Job(glueContext)
job.init(args['JOB_NAME'], args)

print("==================================================")
print("SUCCESS: AWS Glue PySpark Environment Initialized!")
print(f"Running Spark Engine Version: {spark.version}")
print("==================================================")

# 2. Dummy Data Exploration Section (Simulating your EDA framework)
# This creates a dummy dataset in-memory so you can test row/column shapes 
# without needing real data in your Bronze S3 bucket yet.
print("Step 1: Generating sample data structure for pipeline verification...")

dummy_data = [
    ("BofA-1001", "Checking", 1500.50, "2026-07-02"),
    ("BofA-1002", "Savings", 25000.00, "2026-07-02"),
    ("BofA-1003", "Credit", -450.25, "2026-07-02")
]
schema = ["account_id", "account_type", "balance", "transaction_date"]

# Create a distributed PySpark DataFrame
df = spark.createDataFrame(dummy_data, schema)

# 3. Fixing the Shape Bug
# PySpark dataframes do not have a '.shape' property. 
# This is the standard enterprise methodology to extract rows and columns safely:
row_count = df.count()
col_count = len(df.columns)

print(f"SUCCESS: Skeleton Data Processing Complete.")
print(f"Processed DataFrame Shape Details -> Rows: {row_count}, Columns: {col_count}")
print("==================================================")

# 4. Safely Commit and Close the Job Session
# This tells AWS that the processing is complete and spins down the compute cluster to stop billing.
job.commit()
