# AI Chat Log
  
**1. Briefing.** I started by pasting a plan I had written: the brief, what you assess, and the order to work in (profile first, then build layered models with checks).

 >> Install the BigQuery CLI, authenticate and profile the 4 raw tables in the brief. then build 3 layers of tables, staging, intermediate, and marts with facts. Keep rows that need to be audited in a seperate quarantine table to avoid bad data landing in mart tables. 

**2. Setup and profiling.**
> Install the BigQuery CLI, authenticate and profile the 4 raw tables in the brief.
 
Installed the BigQuery CLI and profiled the four raw tables. Found multi-part questions, orphan sessions, Wellbeing as a survey, and pupils and subjects with no data.
 
**3. Seeds and a local copy.**
> Create dbt seeds for the raw-to-scaled score mapping, using the conversion tables published on GOV.UK. Then download all the data once so we can work locally in DuckDB. Well move back to BigQuery at the end.
 
Loaded the 2025 GOV.UK conversion tables as seeds, copied the raw data into DuckDB, and built the three model layers locally.
 
**4. Understanding it before deploying.**
> Before we go any further, I need to understand clearly everything you've done so far.
 
A walkthrough of every model, the scoring, and the tests, ending with four open design questions.
 
**5. Checking the data myself.**
> Give me DuckDB queries I can run to understand the dataset better.
 
I ran the queries and asked about what I didn't understand:
> What is sitting type, and what does it mean?
 
> What does the auto-closed sittings query mean, where `finished_at` is days after `last_answered_at`?
 
The answers led to ordering the history by when the pupil answered (`last_answered_at`), not when the sitting was closed, which had put 10 sittings in the wrong order.
 
**6. Simplifying for reviewers.**
> Drop the cross-dialect SQL for duck db and Big Query and simplify for BigQuery only. With readability as a priority, after correctness. 
 
Rewrote everything as plain BigQuery SQL, applied the gotcha fixes, deployed, and ran the build twice to confirm nothing changes on a re-run.
 
**7. Write-Audit-Publish.**

> Please implement the WAP pattern, publishing tables ONLY after every test has passed.
 
Now the final tables are built as stage copies, tested, and only copied into production if every test passes.

**8. GCSE predictions.**

>Explain how you might predict a pupil's GCSE results from their primary-school
work. Tell us what you would need to build that - what data, what assumptions and why. A
few paragraphs is a complete answer. This is one of the requirements of the assement. Im not super familiar with building forecasating models but i believe a supervised model of some sort is needed with a training dataset. Understanding features is critical, consistency of student performance. 2 students who achieve the same scores but one completing alot faster for example. Exams generally have a time pressure element sometimes. Atom customers are definitely not a random samplea s well. So ideal is training on ATOM owned data set not sure if they have that available. 
 
 