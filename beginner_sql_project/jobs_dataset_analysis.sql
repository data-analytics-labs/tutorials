-- In this repo, there are two files that can be uploaded as a dataset to Google BigQuery. The files are jobs from the HuggingFace dataset filtered down to just data related jobs
-- You can also download all files from https://huggingface.co/datasets/istrelov/freehire-jobs/tree/main and use the python file in this folder in the repo to filter the full
-- dataset down to the rows that you want
-- There is also an API for this dataset if you want real time data instead of a snapshot like this project uses. Make sure to be aware of API limits: https://freehire.me/jobs-api

-- Check what's in the dataset
SELECT *
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-jobs`
LIMIT 1000;

-- Confirm that each public slug is unique to each row
-- These two counts should be equal
SELECT COUNT(1), COUNT(DISTINCT PUBLIC_SLUG)
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-jobs`;

-- How many jobs are there by category?
SELECT CATEGORY, COUNT(DISTINCT PUBLIC_SLUG) AS JOB_COUNT
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-jobs`
GROUP BY CATEGORY;

-- Create table limiting the jobs only to data analytics jobs
CREATE OR REPLACE TABLE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs` AS
SELECT *
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-jobs`
WHERE CATEGORY = 'data_analytics';

-- Check that the table got created correctly
SELECT *
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
LIMIT 1000;

-- Check what percentage of rows have blank values for the columns of interest
SELECT
COUNT(1) AS TOTAL_ROWS,
SUM(CASE WHEN title IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS title_blank_pct,
SUM(CASE WHEN description IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS description_blank_pct,
SUM(CASE WHEN posted_at IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS posted_date_blank_pct,
SUM(CASE WHEN closed_at IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS closed_at_date_blank_pct,
SUM(CASE WHEN salary_min IS NULL OR salary_min = 0 THEN 1 ELSE 0 END) / COUNT(1) * 100 AS salary_min_blank_pct,
SUM(CASE WHEN salary_max IS NULL OR salary_max = 0 THEN 1 ELSE 0 END) / COUNT(1) * 100 AS salary_max_blank_pct,
SUM(CASE WHEN (salary_min IS NULL OR salary_min = 0) OR (salary_max IS NULL OR salary_max = 0) THEN 1 ELSE 0 END) / COUNT(1) * 100 AS salary_partially_blank_pct,
SUM(CASE WHEN experience_years_min IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS experience_min_blank_pct,
SUM(CASE WHEN seniority IS NULL THEN 1 ELSE 0 END) / COUNT(1) * 100 AS seniority_blank_pct
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`;

-- What are the distinct seniority values?
SELECT DISTINCT seniority
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`;

-- Do the title of c_level jobs match that seniority?
SELECT DISTINCT title
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE seniority = 'c_level';

-- Add in a column for cleaned seniority
ALTER TABLE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
ADD COLUMN SENIORITY_CLEAN STRING;

-- Update the SENIORITY_CLEAN column based on keywords in the job title
UPDATE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
SET SENIORITY_CLEAN = CASE WHEN LOWER(title) LIKE ANY ('% intern %', '%internship%') THEN 'intern'
WHEN LOWER(title) LIKE ANY ('% entry %', '%entry level%', '%graduate%', '%new grad%', '%entry-level%', '%junior%', 'jr%', '% jr%', 'jr. %', '%analyst i%', '%associate%', '%early career%', '%trainee%') THEN 'junior'

WHEN LOWER(title) LIKE ANY ('%mid-level%', '%mid level%', '%intermediate%', '% mid %', '%analyst ii%', '%analyst 2%') THEN 'middle'

WHEN LOWER(title) LIKE ANY ('%senior%', 'sr %', 'sr. %', '%analyst 3%', '%analyst iii%') THEN 'senior'

WHEN LOWER(title) LIKE ANY ('%staff%','%lead%','%team lead%') THEN 'staff/lead'

WHEN LOWER(title) LIKE ANY ('%principal%') THEN 'principal'

WHEN LOWER(title) LIKE ANY ('%ceo%', ' %cto%', '%cfo%', '%cio%', '%cdo%', 'coo%', '%coo,%', '%chief%', '%president%', '%vice president%', '%vp%', '%director%', '%head%') THEN 'c_level'
WHEN seniority IS NULL THEN 'Unknown'
ELSE seniority END
-- Update this as needed. Once you run this and populate SENIORITY_CLEAN, change this to a condition matching the rows you need to update
WHERE SENIORITY_CLEAN IS NULL;

-- Check that title, seniority, and seniority_clean got updated correctly
SELECT title, seniority, SENIORITY_CLEAN
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE SENIORITY_CLEAN = 'intern';

-- How many jobs are there by the seniority_clean column?
SELECT SENIORITY_CLEAN, COUNT(distinct public_slug)
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE SENIORITY_CLEAN IS NOT NULL
GROUP BY SENIORITY_CLEAN; 

-- Add a numerical order for seniority
ALTER TABLE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
ADD COLUMN SENIORITY_ORDER INTEGER;

-- Set the order based on the seniority_clean value
UPDATE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
SET SENIORITY_ORDER = 
CASE WHEN SENIORITY_CLEAN = 'intern' THEN 1 
    WHEN SENIORITY_CLEAN = 'junior' THEN 2
    WHEN SENIORITY_CLEAN = 'middle' THEN 3
    WHEN SENIORITY_CLEAN = 'senior' THEN 4
    WHEN SENIORITY_CLEAN = 'staff/lead' THEN 5
    WHEN SENIORITY_CLEAN = 'principal' THEN 6
    WHEN SENIORITY_CLEAN = 'c_level' THEN 7
    ELSE 99 END
WHERE TRUE; 

-- Add the new seniority_order column to the query calculating jobs by seniority_clean 
SELECT SENIORITY_CLEAN, SENIORITY_ORDER, COUNT(distinct public_slug)
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE SENIORITY_CLEAN IS NOT NULL
GROUP BY SENIORITY_CLEAN, SENIORITY_ORDER
ORDER BY SENIORITY_ORDER; 

-- Clean up the staff, lead seniority_clean values
UPDATE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
SET SENIORITY_CLEAN = 'staff/lead'
WHERE SENIORITY_CLEAN LIKE ANY ('%staff%', '%lead%');

-- Get the average number of days open by seniority level
SELECT SENIORITY_ORDER, SENIORITY_CLEAN, AVG(DATE_DIFF(closed_at, posted_at, DAY)) AS DAYS_OPEN
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE closed_at IS NOT NULL AND posted_at IS NOT NULL
GROUP BY SENIORITY_ORDER, SENIORITY_CLEAN
ORDER BY SENIORITY_ORDER;

-- Add in salary midpoint column
ALTER TABLE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
ADD COLUMN SALARY_MID FLOAT64;

-- Update the table to set salary_mid
UPDATE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
SET SALARY_MID = (SALARY_MIN + SALARY_MAX)/2
WHERE SALARY_MIN IS NOT NULL AND SALARY_MAX IS NOT NULL;

-- Find the min, max, avg, and median of salary_mid
SELECT SENIORITY_ORDER, SENIORITY_CLEAN, MIN(SALARY_MID) AS SALARY_MID_MIN, MAX(SALARY_MID) AS SALARY_MID_MAX, AVG(SALARY_MID) AS SALARY_MID_AVG,
APPROX_QUANTILES(SALARY_MID, 100)[OFFSET(50)] AS MEDIAN_SALARY_MID
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE SALARY_MID IS NOT NULL AND SALARY_CURRENCY = 'USD' AND SALARY_PERIOD = 'year'
GROUP BY SENIORITY_ORDER, SENIORITY_CLEAN
ORDER BY SENIORITY_ORDER;

-- Check the distinct salary currency and salary period values
SELECT distinct salary_currency, salary_period
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`;

-- Find the min, max, avg, and median of  minimum years of experience
SELECT SENIORITY_CLEAN, SENIORITY_ORDER, MIN(EXPERIENCE_YEARS_MIN) AS MIN_EXPERIENCE_YEARS_MIN, MAX(EXPERIENCE_YEARS_MIN) AS MAX_EXPERIENCE_YEARS_MIN, AVG(EXPERIENCE_YEARS_MIN) AS AVG_EXPERIENCE_YEARS_MIN, APPROX_QUANTILES(EXPERIENCE_YEARS_MIN, 100)[OFFSET(50)] AS median_EXPERIENCE_YEARS_MIN
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
WHERE SENIORITY_CLEAN IS NOT NULL
GROUP BY SENIORITY_CLEAN, SENIORITY_ORDER
ORDER BY SENIORITY_ORDER;

-- Look at the skills column
SELECT public_slug, skills
FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
LIMIT 1000;

-- Confirm the type of the skills column
SELECT column_name, data_type
FROM `sql-jobs-dataset-analysis.data_jobs_postings.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'data-analytics-jobs';

-- Add a column to make skills into an array type column
ALTER TABLE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
ADD COLUMN skills_array ARRAY<STRING>;

-- Set that column to skills turned into an array
UPDATE `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
SET skills_array = JSON_VALUE_ARRAY(REPLACE(skills, "'", '"'))
WHERE skills IS NOT NULL;

-- Look at public slug, skills, and skills array to make sure that it got updated correctly
select public_slug, skills, skills_array from `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
limit 1000;

-- Find the percentage of jobs requiring sql, python, tableau, and power bi
WITH unnested_skills AS (
    SELECT 
    public_slug, 
    seniority_order,
    seniority_clean, 
    skill
    FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`,
    UNNEST(skills_array) AS skill
),
jobs_with_skill_flags AS (
    SELECT
    public_slug,
    seniority_order,
    seniority_clean,
    MAX(CASE WHEN LOWER(skill) LIKE '%sql%' THEN 1 ELSE 0 END) AS has_sql,
    MAX(CASE WHEN LOWER(skill) LIKE '%python%' THEN 1 ELSE 0 END) AS has_python,
    MAX(CASE WHEN LOWER(skill) LIKE '%tableau%' THEN 1 ELSE 0 END) AS has_tableau,
    MAX(CASE WHEN LOWER(skill) LIKE ANY ('%power bi%', '%powerbi%', '%pbi%') THEN 1 ELSE 0 END) AS has_powerbi
    FROM unnested_skills
    GROUP BY public_slug, seniority_order, seniority_clean
)
SELECT
seniority_order,
seniority_clean,
AVG(has_sql) * 100 AS pct_requires_sql,
AVG(has_python) * 100 AS pct_requires_python,
AVG(has_tableau) * 100 AS pct_requires_tableau,
AVG(has_powerbi) * 100 AS pct_requires_powerbi
FROM jobs_with_skill_flags
GROUP BY seniority_order, seniority_clean
ORDER BY seniority_order
;

-- Use an AI function on the job description to find what level of sql each job requires
SELECT
public_slug,
title,
AI.GENERATE(CONCAT("""
            Review the job description and determine the SQL
            proficiency level required.

            Return TWO separate fields:

            1. sql_proficiency:
            Return ONLY ONE category:
            Beginner, Intermediate, Advanced, or Not Specified.
            Do not include an explanation in this field.

            2. evidence:
            Return an exact quote copied from the job description
            that supports the classification.
            Do not paraphrase or invent evidence.

            If the description does not mention SQL skills or
            provide enough information to classify the level,
            return Not Specified and use:
            No supporting evidence found

            Job description:
            """,
            description
            ),
        output_schema => """
            sql_proficiency STRING NOT NULL OPTIONS(
                description = 'Only the SQL proficiency category: Beginner, Intermediate, Advanced, or Not Specified',
                `enum` = ['Beginner', 'Intermediate', 'Advanced', 'Not Specified']
            ),
            evidence STRING NOT NULL OPTIONS(
                description = 'An exact quote from the job description supporting the SQL proficiency classification, or No supporting evidence found'
            )
        """

        ).* EXCEPT(full_response, status)
        FROM `sql-jobs-dataset-analysis.data_jobs_postings.data-analytics-jobs`
        WHERE description IS NOT NULL AND TRIM(description) != ''
        LIMIT 1000;
