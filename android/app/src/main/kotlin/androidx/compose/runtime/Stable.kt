package androidx.compose.runtime

/**
 * Minimal stub of `androidx.compose.runtime.Stable`.
 *
 * The vendored Mihon source-api marks model types with this annotation for
 * Compose stability tracking. This project does not ship Compose, so a local
 * annotation with the same fully-qualified name satisfies the ABI without
 * pulling in the Compose runtime. The annotation is BINARY-retained metadata
 * and is never read reflectively by extension code.
 */
@Retention(AnnotationRetention.BINARY)
@Target(
    AnnotationTarget.CLASS,
    AnnotationTarget.FUNCTION,
    AnnotationTarget.PROPERTY,
    AnnotationTarget.TYPEALIAS,
)
annotation class Stable
