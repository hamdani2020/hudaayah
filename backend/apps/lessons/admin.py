from django.contrib import admin, messages

from .models import ContentSource, Lesson, Surah
from .publishing import PublishError, earlier_surahs_unpublished, publish_surah


@admin.action(description="Mark reviewed & publish")
def mark_reviewed_and_publish(modeladmin, request, queryset):
    """Publish selected items and stamp the audit trail (R9)."""
    count = 0
    for obj in queryset:
        obj.mark_published(by=request.user)
        count += 1
    modeladmin.message_user(request, f"Published {count} item(s).")


@admin.register(ContentSource)
class ContentSourceAdmin(admin.ModelAdmin):
    list_display = ("provider", "resource_type", "provider_ref", "language",
                    "attribution", "caching_policy_ref")
    list_filter = ("provider", "resource_type", "language")
    search_fields = ("provider_ref", "attribution")


@admin.register(Lesson)
class LessonAdmin(admin.ModelAdmin):
    list_display = ("title", "order", "surah", "ayah_start", "ayah_end",
                    "status", "approved_by", "approved_at")
    list_filter = ("status", "surah")
    search_fields = ("title",)
    actions = [mark_reviewed_and_publish]
    # Audit fields are set via the publish action, never hand-edited.
    readonly_fields = ("approved_by", "approved_at", "created_at", "updated_at")
    fields = (
        "title", "order", "objectives",
        "surah", "ayah_start", "ayah_end",
        "translation_source", "recitation_source",
        "status", "approved_by", "approved_at",
        "created_at", "updated_at",
    )


@admin.action(description="Publish surah (needs a reviewer)")
def publish_selected_surahs(modeladmin, request, queryset):
    """Publish all draft/in-review lessons and exercises of each selected surah."""
    for surah in queryset.order_by("shortest_rank", "number"):
        try:
            result = publish_surah(surah, by=request.user)
        except PublishError as exc:
            modeladmin.message_user(request, str(exc), level=messages.ERROR)
            continue
        modeladmin.message_user(
            request,
            f"Surah {surah.number}: published {result['lessons']} lesson(s) and "
            f"{result['exercises']} exercise(s).",
        )
        behind = earlier_surahs_unpublished(surah)
        if behind:
            modeladmin.message_user(
                request,
                f"Note: shorter surahs still have unpublished lessons: "
                f"{', '.join(map(str, behind))}.",
                level=messages.WARNING,
            )


@admin.register(Surah)
class SurahAdmin(admin.ModelAdmin):
    list_display = ("number", "word_count", "shortest_rank", "reviewed_by", "reviewed_at")
    list_filter = ("reviewed_by",)
    ordering = ("number",)
    # Counts and ranks are written by `generate_lessons`; staff set the reviewer.
    readonly_fields = ("word_count", "shortest_rank", "reviewed_at")
    actions = [publish_selected_surahs]
