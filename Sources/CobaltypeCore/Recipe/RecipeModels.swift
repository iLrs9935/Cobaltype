import Foundation

/// Lightweight Codable dynamic parameter value for serialized `Recipe` steps in `CobaltypeCore`.
public enum RecipeParam: Equatable, Hashable, Sendable, Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([RecipeParam])
    case object([String: RecipeParam])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([RecipeParam].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: RecipeParam].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported RecipeParam JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let v): try container.encode(v)
        case .int(let v): try container.encode(v)
        case .double(let v): try container.encode(v)
        case .string(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        }
    }

    public var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }
    public var intValue: Int? {
        switch self {
        case .int(let v): return v
        case .double(let v): return Int(exactly: v)
        default: return nil
        }
    }
    public var doubleValue: Double? {
        switch self {
        case .double(let v): return v
        case .int(let v): return Double(v)
        default: return nil
        }
    }
    public var boolValue: Bool? {
        if case .bool(let v) = self { return v }
        return nil
    }
    public var stringArray: [String]? {
        if case .array(let arr) = self { return arr.compactMap(\.stringValue) }
        return nil
    }
    public var intArray: [Int]? {
        if case .array(let arr) = self { return arr.compactMap(\.intValue) }
        return nil
    }
    public var objectValue: [String: RecipeParam]? {
        if case .object(let obj) = self { return obj }
        return nil
    }
}

/// Supported processing step types in a Cobaltype `Recipe`.
public enum RecipeStepKind: String, CaseIterable, Sendable, Codable, Identifiable {
    case redact = "redact"
    case cutout = "cutout"
    case studioFrame = "studio_frame"
    case smartCrop = "smart_crop"
    case resize = "resize"
    case transform = "transform"
    case convert = "convert"
    case compress = "compress"
    case optimize = "optimize"
    case contentAwareCompress = "content_aware_compress"
    case platformPack = "platform_pack"
    case auditQuality = "audit_quality"
    case auditProvenance = "audit_provenance"
    case extractFrames = "extract_frames"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .redact: return L("隐私脱敏")
        case .cutout: return L("智能抠图")
        case .studioFrame: return L("杂志风精装")
        case .smartCrop: return L("智能裁剪")
        case .resize: return L("尺寸缩放")
        case .transform: return L("旋转与裁剪")
        case .convert: return L("格式转换")
        case .compress: return L("目标体积压缩")
        case .optimize: return L("多目标约束优化")
        case .contentAwareCompress: return L("内容感知压缩")
        case .platformPack: return L("多平台资产包")
        case .auditQuality: return L("画质审核")
        case .auditProvenance: return L("来源审核")
        case .extractFrames: return L("动态帧提取")
        }
    }

    /// Whether this step modifies pixel data in memory (vs read-only audit or final encode).
    public var modifiesPixels: Bool {
        switch self {
        case .redact, .cutout, .studioFrame, .smartCrop, .resize, .transform:
            return true
        default:
            return false
        }
    }

    /// Whether this step produces encoded output bytes.
    public var encodesOutput: Bool {
        switch self {
        case .convert, .compress, .optimize, .contentAwareCompress, .platformPack, .extractFrames:
            return true
        default:
            return false
        }
    }
}

/// Optional conditional guard deciding whether a recipe step executes for the current image.
public struct RecipeCondition: Equatable, Hashable, Sendable, Codable {
    public var hasAlpha: Bool?
    public var minWidth: Int?
    public var maxWidth: Int?
    public var minHeight: Int?
    public var maxHeight: Int?
    public var minBytes: Int?
    public var formats: [String]?
    public var hasPrivacyMetadata: Bool?
    public var hasC2PA: Bool?

    public init(
        hasAlpha: Bool? = nil,
        minWidth: Int? = nil,
        maxWidth: Int? = nil,
        minHeight: Int? = nil,
        maxHeight: Int? = nil,
        minBytes: Int? = nil,
        formats: [String]? = nil,
        hasPrivacyMetadata: Bool? = nil,
        hasC2PA: Bool? = nil
    ) {
        self.hasAlpha = hasAlpha
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.minHeight = minHeight
        self.maxHeight = maxHeight
        self.minBytes = minBytes
        self.formats = formats
        self.hasPrivacyMetadata = hasPrivacyMetadata
        self.hasC2PA = hasC2PA
    }

    enum CodingKeys: String, CodingKey {
        case hasAlpha = "has_alpha"
        case minWidth = "min_width"
        case maxWidth = "max_width"
        case minHeight = "min_height"
        case maxHeight = "max_height"
        case minBytes = "min_bytes"
        case formats
        case hasPrivacyMetadata = "has_privacy_metadata"
        case hasC2PA = "has_c2pa"
    }
}

/// Failure handling strategy for recipe execution.
public enum RecipeFailurePolicy: String, CaseIterable, Sendable, Codable {
    case stop = "stop"
    case skipFailedStep = "skip_failed_step"
}

/// Single step inside a serializable Cobaltype recipe.
public struct RecipeStep: Equatable, Sendable, Codable, Identifiable {
    public var id: String
    public var type: RecipeStepKind
    public var enabled: Bool
    public var when: RecipeCondition?
    public var params: [String: RecipeParam]
    public var label: String?

    public init(
        id: String,
        type: RecipeStepKind,
        enabled: Bool = true,
        when: RecipeCondition? = nil,
        params: [String: RecipeParam] = [:],
        label: String? = nil
    ) {
        self.id = id
        self.type = type
        self.enabled = enabled
        self.when = when
        self.params = params
        self.label = label
    }

    enum CodingKeys: String, CodingKey {
        case id, type, enabled, when, params, label
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.type = try c.decode(RecipeStepKind.self, forKey: .type)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.when = try c.decodeIfPresent(RecipeCondition.self, forKey: .when)
        self.params = try c.decodeIfPresent([String: RecipeParam].self, forKey: .params) ?? [:]
        self.label = try c.decodeIfPresent(String.self, forKey: .label)
    }
}

/// Optional parallel output branch executing from the shared in-memory canvas at the end of main steps.
public struct RecipeBranch: Equatable, Sendable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var suffix: String
    public var steps: [RecipeStep]

    public init(id: String, name: String, suffix: String, steps: [RecipeStep]) {
        self.id = id
        self.name = name
        self.suffix = suffix
        self.steps = steps
    }
}

/// Versioned, serializable, reusable image processing pipeline definition.
public struct Recipe: Equatable, Sendable, Codable, Identifiable {
    public static let currentSchemaVersion = "1.0"

    public var schemaVersion: String
    public var id: String
    public var name: String
    public var description: String?
    public var parameters: [String: String]?
    public var steps: [RecipeStep]
    public var branches: [RecipeBranch]?
    public var onFailure: RecipeFailurePolicy

    public init(
        schemaVersion: String = Recipe.currentSchemaVersion,
        id: String = UUID().uuidString,
        name: String,
        description: String? = nil,
        parameters: [String: String]? = nil,
        steps: [RecipeStep],
        branches: [RecipeBranch]? = nil,
        onFailure: RecipeFailurePolicy = .stop
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.name = name
        self.description = description
        self.parameters = parameters
        self.steps = steps
        self.branches = branches
        self.onFailure = onFailure
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case id, name, description, parameters, steps, branches
        case onFailure = "on_failure"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(String.self, forKey: .schemaVersion) ?? Recipe.currentSchemaVersion
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try c.decode(String.self, forKey: .name)
        self.description = try c.decodeIfPresent(String.self, forKey: .description)
        self.parameters = try c.decodeIfPresent([String: String].self, forKey: .parameters)
        self.steps = try c.decode([RecipeStep].self, forKey: .steps)
        self.branches = try c.decodeIfPresent([RecipeBranch].self, forKey: .branches)
        self.onFailure = try c.decodeIfPresent(RecipeFailurePolicy.self, forKey: .onFailure) ?? .stop
    }

    /// Encode recipe as formatted JSON string for saving/sharing.
    public func toJSONString() throws -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try enc.encode(self)
        return String(decoding: data, as: UTF8.self)
    }

    /// Decode recipe from JSON data.
    public static func fromJSON(_ data: Data) throws -> Recipe {
        try JSONDecoder().decode(Recipe.self, from: data)
    }

    /// Built-in production recipe templates ready for GUI, CLI, and MCP reuse.
    public static var builtInTemplates: [Recipe] { [
        Recipe(
            id: "screenshot_delivery",
            name: L("软件截图交付流水线"),
            description: L("隐私自动脱敏 → 杂志风精装 → 目标体积压缩（500KB）→ 画质审核"),
            steps: [
                RecipeStep(id: "s1_redact", type: .redact, params: ["auto_detect": .bool(true), "style": .string("solid")]),
                RecipeStep(id: "s2_studio", type: .studioFrame, params: ["preset": .string("editorial_blue_white"), "chrome": .string("macos_window"), "padding": .int(72)]),
                RecipeStep(id: "s3_compress", type: .compress, params: ["target_size": .string("500KB"), "format": .string("png")]),
                RecipeStep(id: "s4_audit", type: .auditQuality, params: ["min_ssim": .double(0.95)])
            ]
        ),
        Recipe(
            id: "ecommerce_product",
            name: L("电商商品精修流水线"),
            description: L("智能主体抠图 → 纯白背景替换与居中 → 1200×1200 缩放 → 高保真优化"),
            steps: [
                RecipeStep(id: "e1_cutout", type: .cutout, params: ["background": .string("#FFFFFF"), "trim_transparent": .bool(true)]),
                RecipeStep(id: "e2_resize", type: .resize, params: ["width": .int(1200), "height": .int(1200), "fit": .string("fit")]),
                RecipeStep(id: "e3_optimize", type: .optimize, params: ["max_bytes": .int(350_000), "min_ssim": .double(0.96), "format": .string("jpeg")])
            ]
        ),
        Recipe(
            id: "multi_platform_publish",
            name: L("多平台发布资产流水线"),
            description: L("来源凭证审核 → 清理隐私元数据 → 导出小红书 / X / GitHub OG 多规格资产包"),
            steps: [
                RecipeStep(id: "p1_forensics", type: .auditProvenance, params: [:]),
                RecipeStep(id: "p2_pack", type: .platformPack, params: ["presets": .array([.string("xiaohongshu_3x4"), .string("x_post_16x9"), .string("og_image")])])
            ]
        ),
        Recipe(
            id: "tech_doc_figure",
            name: L("技术文档配图优化流水线"),
            description: L("内容感知压缩（保护文字与细线条）→ 文字清晰度与体积约束审核"),
            steps: [
                RecipeStep(id: "t1_cac", type: .contentAwareCompress, params: ["target_size": .string("300KB"), "format": .string("auto")]),
                RecipeStep(id: "t2_audit", type: .auditQuality, params: ["min_ssim": .double(0.96), "evaluate_ocr": .bool(true)])
            ]
        )
    ] }
}

// MARK: - Validation, Dry Run & Telemetry Reports

public struct RecipeValidationIssue: Equatable, Sendable, Codable {
    public let severity: String // "error" | "warning"
    public let stepId: String?
    public let message: String

    enum CodingKeys: String, CodingKey {
        case severity
        case stepId = "step_id"
        case message
    }
}

public struct RecipeValidationReport: Equatable, Sendable, Codable {
    public let valid: Bool
    public let schemaVersion: String
    public let stepCount: Int
    public let branchCount: Int
    public let issues: [RecipeValidationIssue]

    enum CodingKeys: String, CodingKey {
        case valid
        case schemaVersion = "schema_version"
        case stepCount = "step_count"
        case branchCount = "branch_count"
        case issues
    }
}

public struct RecipeDryRunStep: Equatable, Sendable, Codable {
    public let stepId: String
    public let type: String
    public let willExecute: Bool
    public let skipReason: String?
    public let summary: String
    public let expectedSurfaceMode: String

    enum CodingKeys: String, CodingKey {
        case stepId = "step_id"
        case type
        case willExecute = "will_execute"
        case skipReason = "skip_reason"
        case summary
        case expectedSurfaceMode = "expected_surface_mode"
    }
}

public struct RecipeDryRunPlan: Equatable, Sendable, Codable {
    public let recipeName: String
    public let valid: Bool
    public let inputFormat: String?
    public let inputDimensions: String?
    public let steps: [RecipeDryRunStep]
    public let branchNames: [String]
    public let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case recipeName = "recipe_name"
        case valid
        case inputFormat = "input_format"
        case inputDimensions = "input_dimensions"
        case steps
        case branchNames = "branch_names"
        case warnings
    }
}

public struct RecipeStepTelemetry: Equatable, Sendable, Codable {
    public let stepId: String
    public let type: String
    public let status: String // "succeeded" | "skipped" | "failed"
    public let elapsedMs: Int
    public let inputWidth: Int
    public let inputHeight: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let inputBytes: Int?
    public let outputBytes: Int?
    public let summary: String
    public let warnings: [String]
    public let error: String?

    enum CodingKeys: String, CodingKey {
        case stepId = "step_id"
        case type, status
        case elapsedMs = "elapsed_ms"
        case inputWidth = "input_width"
        case inputHeight = "input_height"
        case outputWidth = "output_width"
        case outputHeight = "output_height"
        case inputBytes = "input_bytes"
        case outputBytes = "output_bytes"
        case summary, warnings, error
    }
}

public struct RecipeArtifactOutput: Equatable, Sendable, Codable {
    public let label: String
    public let path: String
    public let format: String
    public let bytes: Int
    public let width: Int
    public let height: Int
}

public struct RecipeExecutionReport: Equatable, Sendable, Codable {
    public let recipeId: String
    public let recipeName: String
    public let status: String // "succeeded" | "partial" | "failed" | "cancelled"
    public let inputPath: String?
    public let outputPath: String?
    public let outputFormat: String?
    public let originalBytes: Int
    public let finalBytes: Int?
    public let originalWidth: Int
    public let originalHeight: Int
    public let finalWidth: Int
    public let finalHeight: Int
    public let steps: [RecipeStepTelemetry]
    public let additionalOutputs: [RecipeArtifactOutput]
    public let qualityAudit: QualityComparisonReport?
    public let warnings: [String]
    public let error: String?
    public let elapsedMs: Int

    enum CodingKeys: String, CodingKey {
        case recipeId = "recipe_id"
        case recipeName = "recipe_name"
        case status
        case inputPath = "input_path"
        case outputPath = "output_path"
        case outputFormat = "output_format"
        case originalBytes = "original_bytes"
        case finalBytes = "final_bytes"
        case originalWidth = "original_width"
        case originalHeight = "original_height"
        case finalWidth = "final_width"
        case finalHeight = "final_height"
        case steps
        case additionalOutputs = "additional_outputs"
        case qualityAudit = "quality_audit"
        case warnings, error
        case elapsedMs = "elapsed_ms"
    }
}
