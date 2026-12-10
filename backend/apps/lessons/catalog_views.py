"""Surah catalog, per-surah lessons and the Learn tab summary (full-quran-path R2, R4)."""
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.authentication import BearerTokenAuthentication
from apps.common.errors import AppError

from .catalog import ORDER_SHORTEST, ORDERS, lesson_counts, surah_order, surah_rows, valid_surah
from .models import Lesson
from .services import continue_lesson, lesson_states


class SurahNotFound(AppError):
    code = "surah_not_found"
    message = "Surah not found."
    http_status = 404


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
        out = []
        for lesson in lessons:
            st = states[lesson.id]
            out.append({
                "id": lesson.id,
                "title": lesson.title,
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
