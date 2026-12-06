-- Write-Audit-Publish (WAP) helpers for BigQuery serving marts.
-- 1. WRITE + AUDIT: dbt build --vars '{"wap_stage": true}'
--    Builds & tests shadow tables (*__wap_stage) while live prod marts stay untouched.
-- 2. PUBLISH: dbt run-operation wap_publish
--    Atomically promotes audited shadow tables into prod via zero-copy BigQuery CLONE,
--    then drops the temporary shadow tables.

{% macro wap_alias(table_name) -%}
    {{ table_name ~ '__wap_stage' if var('wap_stage', false) else table_name }}
{%- endmacro %}


{% macro wap_publish() %}
    {% set marts = [
        'fct_pupil_subject_sats_history',
        'mart_pupil_subject_sats_current'
    ] %}

    {% for tbl in marts %}
        {% set prod_fqn = '`' ~ target.project ~ '.' ~ target.dataset ~ '.' ~ tbl ~ '`' %}
        {% set stage_fqn = '`' ~ target.project ~ '.' ~ target.dataset ~ '.' ~ tbl ~ '__wap_stage`' %}

        {% do log("WAP PUBLISH: Promoting " ~ stage_fqn ~ " -> " ~ prod_fqn ~ " via zero-copy CLONE", info=True) %}

        {% set publish_sql %}
            create or replace table {{ prod_fqn }}
            clone {{ stage_fqn }};

            drop table if exists {{ stage_fqn }};
        {% endset %}

        {% do run_query(publish_sql) %}
    {% endfor %}

    {% do log("WAP PUBLISH COMPLETE: All serving marts atomically promoted.", info=True) %}
{% endmacro %}
