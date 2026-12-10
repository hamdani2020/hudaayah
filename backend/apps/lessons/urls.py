from django.urls import path

from .catalog_views import LearnView, SurahLessonsView, SurahListView
from .views import LessonDetailView, LessonListView

urlpatterns = [
    path("lessons/", LessonListView.as_view(), name="lesson-list"),
    path("lessons/<int:pk>/", LessonDetailView.as_view(), name="lesson-detail"),
    path("surahs/", SurahListView.as_view(), name="surah-list"),
    path("surahs/<int:number>/lessons/", SurahLessonsView.as_view(), name="surah-lessons"),
    path("learn/", LearnView.as_view(), name="learn"),
]
