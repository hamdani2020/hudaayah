"""Surah catalog, per-surah lessons and the Learn tab summary (full-quran-path R2, R4)."""
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.authentication import BearerTokenAuthentication
from apps.common.errors import AppError

from .catalog import ORDER_SHORTEST, ORDERS, lesson_counts, surah_order, surah_rows, valid_surah
from .display import chapter_meta_or_empty, display_title
from .models import Lesson
from .services import (
    READER_MAX_PAGE_SIZE,
    READER_PAGE_SIZE,
    build_surah_page,
    continue_lesson,
    lesson_states,
    resolve_reciter_id,
)


class SurahNotFound(AppError):
    code = "surah_not_found"
    message = "Surah not found."
    http_status = 404


class PageNotFound(AppError):
    code = "page_not_found"
    message = "That page does not exist."
    http_status = 404


class InvalidPage(AppError):
    code = "invalid_page"
    message = "page and per_page must be positive whole numbers."
    http_status = 400


class InvalidOrder(AppError):
    code = "invalid_order"
    message = "order must be 'shortest' or 'mushaf'."
    http_status = 400


class _Authed(APIView):
    authentication_classes = [BearerTokenAuthentication]
    permission_classes = [IsAuthenticated]


class SurahListView(_Authed):
    """GET /surahs/ — all 114 surahs in Mushaf order, readable whether or not published."""

    def get(self, request):
        return Response({"surahs": surah_rows(request.user)})


class SurahLessonsView(_Authed):
    """GET /surahs/{n}/lessons/ — published lessons of one surah with the user's state."""

    def get(self, request, number: int):
        if not valid_surah(number):
            raise SurahNotFound()
        states = {s["lesson_id"]: s for s in lesson_states(request.user, surah=number)}
        lessons = Lesson.objects.filter(id__in=states).order_by("order", "id")
        meta = chapter_meta_or_empty()
        out = []
        for lesson in lessons:
            st = states[lesson.id]
            out.append({
                "id": lesson.id,
                "title": display_title(lesson, meta),
                "surah": lesson.surah,
                "ayah_start": lesson.ayah_start,
                "ayah_end": lesson.ayah_end,
                "state": st["state"],
                "exercises_total": st["exercises_total"],
                "exercises_answered": st["exercises_answered"],
                "completed_at": st["completed_at"].isoformat() if st["completed_at"] else None,
            })
        return Response({"surah": number, "lessons": out})


class LearnView(_Authed):
    """GET /learn/?order=shortest|mushaf — review count, continue lesson, per-surah progress."""

    def get(self, request):
        order = request.query_params.get("order", ORDER_SHORTEST)
        if order not in ORDERS:
            raise InvalidOrder()
        from apps.review.scheduler import due_items

        counts = lesson_counts(request.user)
        surahs = [
            {
                "number": n,
                "published_lessons": counts.get(n, {}).get("published", 0),
                "completed_lessons": counts.get(n, {}).get("completed", 0),
            }
            for n in surah_order(order)
        ]
        return Response({
            "order": order,
            "review_count": due_items(request.user).count(),
            "continue": continue_lesson(request.user, order),
            "surahs": surahs,
        })


def _positive_int(raw, default: int) -> int:
    if raw is None:
        return default
    try:
        value = int(raw)
    except (TypeError, ValueError):
        raise InvalidPage()
    if value < 1:
        raise InvalidPage()
    return value


class SurahAyahsView(_Authed):
    """GET /surahs/{n}/ayahs/?page=&per_page=&reciter= — reader content in pages.

    Works for every surah, published lessons or not. Quran text, translation and audio
    come from QF through the adapter; nothing is stored.
    """

    def get(self, request, number: int):
        if not valid_surah(number):
            raise SurahNotFound()
        page = _positive_int(request.query_params.get("page"), 1)
        per_page = min(_positive_int(request.query_params.get("per_page"), READER_PAGE_SIZE),
                       READER_MAX_PAGE_SIZE)
        reciter = resolve_reciter_id(request.query_params.get("reciter"), request.user)
        data = build_surah_page(number, page, per_page, reciter)
        if data is None:
            raise PageNotFound()
        return Response(data)
