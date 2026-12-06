{#-
    KS2 scaled scores (80-120) from a share of marks. Shared by int_sitting_scores (one sitting)
    and fct_pupil_subject_sats_history (all sittings to date).

    Each paper's raw mark is round(share x paper total), looked up directly in the GOV.UK table
    for the row's conversion_exam_year, so the share is never rounded to a whole percentage first.
    Maths uses the Mathematics paper, English the mean of Reading and GPS, and other academic
    subjects the mean of all three (benchmark_curve, from seeds/subject_sats_config.csv).
-#}

{% macro ks2_papers() %}
    {#- alias, GOV.UK paper name, total marks (tests/assert_ks2_conversion_anchors.sql checks
        these against the seed) -#}
    {{ return([
        ('maths', 'Mathematics', 110),
        ('reading', 'English Reading', 50),
        ('gps', 'English GPS', 70),
    ]) }}
{% endmacro %}


{#- Selects every column of `relation` plus the score and below-minimum flag. `relation` needs
    benchmark_curve and conversion_exam_year columns. -#}
{% macro add_ks2_scaled_score(relation, share, score_column, below_minimum_column) %}
    select
        x.*,
        case x.benchmark_curve
            when 'mathematics' then maths.scaled_score
            when 'english_combined' then cast(round((reading.scaled_score + gps.scaled_score) / 2.0) as int64)
            when 'ks2_composite' then cast(round((maths.scaled_score + reading.scaled_score + gps.scaled_score) / 3.0) as int64)
        end as {{ score_column }},
        -- True only when every paper in the score is below DfE's minimum (raw mark 0-2, floored at 80)
        case x.benchmark_curve
            when 'mathematics' then maths.is_below_minimum_threshold
            when 'english_combined' then reading.is_below_minimum_threshold and gps.is_below_minimum_threshold
            when 'ks2_composite' then maths.is_below_minimum_threshold and reading.is_below_minimum_threshold and gps.is_below_minimum_threshold
        end as {{ below_minimum_column }}
    from {{ relation }} as x
    {%- for alias, paper, total_marks in ks2_papers() %}
    left join {{ ref('stg_sats_conversion_curve') }} as {{ alias }}
        on {{ alias }}.exam_year = x.conversion_exam_year
        and {{ alias }}.sats_paper = '{{ paper }}'
        and {{ alias }}.raw_score = cast(round(x.{{ share }} * {{ total_marks }}) as int64)
    {%- endfor %}
{% endmacro %}
