use schemars::schema_for;
use serde_json::json;
use workspace_validator::contracts::{config::Config, report::ValidationReport};

#[test]
fn checked_in_schemas_match_rust_contracts() {
    let config = serde_json::to_value(schema_for!(Config)).unwrap();
    let report = serde_json::to_value(schema_for!(ValidationReport)).unwrap();
    assert_eq!(
        config,
        serde_json::from_str::<serde_json::Value>(include_str!("../schemas/config.schema.json"))
            .unwrap()
    );
    assert_eq!(
        report,
        serde_json::from_str::<serde_json::Value>(include_str!("../schemas/report.schema.json"))
            .unwrap()
    );
}

#[test]
fn config_schema_exposes_runtime_bounds_and_id_contracts() {
    let schema = serde_json::to_value(schema_for!(Config)).unwrap();
    assert_eq!(
        schema.pointer("/properties/schemaVersion/minimum"),
        Some(&json!(6))
    );
    assert_eq!(
        schema.pointer("/properties/schemaVersion/maximum"),
        Some(&json!(6))
    );
    assert_eq!(
        schema.pointer("/properties/outputLimitBytes/minimum"),
        Some(&json!(4096))
    );
    assert_eq!(
        schema.pointer("/properties/outputLimitBytes/maximum"),
        Some(&json!(16_777_216))
    );
    assert_eq!(
        schema.pointer("/$defs/CheckConfig/properties/timeoutSeconds/minimum"),
        Some(&json!(1))
    );
    assert_eq!(
        schema.pointer("/$defs/CheckConfig/properties/timeoutSeconds/maximum"),
        Some(&json!(86_400))
    );
    assert!(schema.pointer("/$defs/SuiteConfig/oneOf").is_none());
    assert!(schema.pointer("/properties/groups").is_some());
    assert!(schema.pointer("/properties/defaultGroup").is_some());
    assert_eq!(
        schema.pointer("/$defs/CheckConfig/properties/id/pattern"),
        Some(&json!(r"^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$"))
    );
    assert!(schema
        .pointer("/$defs/CheckConfig/properties/workingDirectory")
        .is_none());
    assert!(schema
        .pointer("/$defs/SuiteConfig/properties/workingDirectory")
        .is_some());
    assert!(schema
        .pointer("/$defs/GroupConfig/properties/workingDirectory")
        .is_none());
    assert_eq!(
        schema.pointer("/$defs/CheckConfig/properties/label/pattern"),
        Some(&json!(r"\S"))
    );
    assert_eq!(
        schema.pointer("/$defs/CheckConfig/properties/args/items/pattern"),
        Some(&json!(r"^[^\u0000]*$"))
    );
    assert!(schema
        .pointer("/$defs/CheckConfig/properties/dependsOn")
        .is_none());
    assert_eq!(
        schema.pointer("/$defs/SuiteCheckConfig/properties/checkId/pattern"),
        Some(&json!(r"^[a-z][a-z0-9]*(?:[._-][a-z0-9]+)*$"))
    );
    assert!(schema
        .pointer("/$defs/SuiteCheckConfig/properties/args")
        .is_none());
    assert!(schema
        .pointer("/$defs/SuiteCheckConfig/properties/parameters")
        .is_some());
    assert!(schema.pointer("/$defs/ParameterValue/anyOf").is_some());
    assert!(schema
        .pointer("/$defs/SuiteCheckConfig/properties/dependsOn")
        .is_some());
}

#[test]
fn report_schema_separates_group_suite_and_check_results() {
    let schema = serde_json::to_value(schema_for!(ValidationReport)).unwrap();
    assert_eq!(
        schema.pointer("/properties/schemaVersion/minimum"),
        Some(&json!(4))
    );
    assert_eq!(
        schema.pointer("/properties/schemaVersion/maximum"),
        Some(&json!(4))
    );
    assert!(schema
        .pointer("/$defs/SuiteResult/properties/workingDirectory")
        .is_some());
    assert!(schema
        .pointer("/$defs/GroupResult/properties/workingDirectory")
        .is_none());
    assert!(schema.pointer("/properties/groups").is_some());
    let suite_result_definitions = schema["$defs"]
        .as_object()
        .unwrap()
        .keys()
        .filter(|name| name.ends_with("SuiteResult"))
        .collect::<Vec<_>>();
    assert_eq!(suite_result_definitions, ["SuiteResult"]);
}
