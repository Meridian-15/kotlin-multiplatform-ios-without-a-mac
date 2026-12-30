package com.example.kmpios

data class ChecklistItem(
    val id: String,
    val title: String,
    val detail: String,
    val done: Boolean,
)

data class ChecklistState(
    val items: List<ChecklistItem>,
) {
    val completedCount: Int
        get() = items.count { it.done }

    val totalCount: Int
        get() = items.size

    val progressFraction: Float
        get() = if (items.isEmpty()) 0f else completedCount.toFloat() / items.size.toFloat()

    val progressPercent: Int
        get() = if (items.isEmpty()) 0 else (completedCount * 100) / items.size

    fun toggle(id: String): ChecklistState = copy(
        items = items.map { item ->
            if (item.id == id) item.copy(done = !item.done) else item
        },
    )

    fun reset(): ChecklistState = defaultChecklist()
}

fun defaultChecklist(): ChecklistState = ChecklistState(
    items = listOf(
        ChecklistItem(
            id = "shared-code",
            title = "Shared Kotlin logic",
            detail = "Compiled in commonMain and verified across targets.",
            done = true,
        ),
        ChecklistItem(
            id = "sim-tests",
            title = "iOS simulator unit tests",
            detail = "Executed natively with :shared:iosSimulatorArm64Test.",
            done = true,
        ),
        ChecklistItem(
            id = "compose-ui",
            title = "Compose Multiplatform UI",
            detail = "Rendered inside SwiftUI via ComposeUIViewController.",
            done = true,
        ),
        ChecklistItem(
            id = "testflight",
            title = "Signed TestFlight archive",
            detail = "Add Apple signing secrets and push a v* tag to ship.",
            done = false,
        ),
    ),
)
