package dev.kodrift.mood_weather_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Mood Weather home-screen widget (v1.11.0).
 *
 * A dark-frosted obsidian card showing the active mood (gradient
 * orb + name + feeling), the live weather line when one is known
 * (e.g. "15° Kharian" — hidden when the app has no live weather,
 * never faked), and the active quote. Tapping the widget opens
 * the app on Home.
 *
 * Data comes from the home_widget shared preferences written by
 * HomeWidgetService in Dart. Keys must stay in sync with
 * lib/services/home_widget_service.dart:
 * mood_id, mood_name, mood_feeling, weather_line, quote_text,
 * quote_author. The orb is an XML radial-gradient drawable per
 * mood (no binary artwork — the mood WebPs are not in the repo).
 */
class MoodWeatherWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val moodId = widgetData.getString(KEY_MOOD_ID, null) ?: "khush"
        val moodName = widgetData.getString(KEY_MOOD_NAME, null)
            ?.takeIf { it.isNotBlank() } ?: "Khush"
        val feeling = widgetData.getString(KEY_MOOD_FEELING, null)
            ?.takeIf { it.isNotBlank() } ?: "Bright & Joyful"
        val weatherLine = widgetData.getString(KEY_WEATHER_LINE, null)
            ?.takeIf { it.isNotBlank() }
        val quoteText = widgetData.getString(KEY_QUOTE_TEXT, null)
            ?.takeIf { it.isNotBlank() }
            ?: "Your mood becomes the weather."
        val quoteAuthor = widgetData.getString(KEY_QUOTE_AUTHOR, null)
            ?.takeIf { it.isNotBlank() } ?: "Mood Weather"

        // Status line: feeling, plus the live weather when known.
        val statusLine = if (weatherLine != null) {
            "$feeling  ·  $weatherLine"
        } else {
            feeling
        }

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(
                context.packageName,
                R.layout.mood_weather_widget
            ).apply {
                setImageViewResource(R.id.widget_orb, orbDrawableFor(moodId))
                setTextViewText(R.id.widget_mood_name, moodName)
                setTextViewText(R.id.widget_status_line, statusLine)
                setTextViewText(R.id.widget_quote, quoteText)
                setTextViewText(R.id.widget_quote_author, "— $quoteAuthor")
                setViewVisibility(R.id.widget_quote, View.VISIBLE)
                setViewVisibility(R.id.widget_quote_author, View.VISIBLE)
                // Tap anywhere on the card opens the app (Home).
                val launchIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java
                )
                setOnClickPendingIntent(R.id.widget_root, launchIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    /** Gradient orb drawable for a mood id (XML, no binaries). */
    private fun orbDrawableFor(moodId: String): Int = when (moodId) {
        "udaas" -> R.drawable.mood_orb_udaas
        "ghussa" -> R.drawable.mood_orb_ghussa
        "thakaHua" -> R.drawable.mood_orb_thaka
        "pareshan" -> R.drawable.mood_orb_pareshan
        "purSukoon" -> R.drawable.mood_orb_sukoon
        else -> R.drawable.mood_orb_khush
    }

    private companion object {
        const val KEY_MOOD_ID = "mood_id"
        const val KEY_MOOD_NAME = "mood_name"
        const val KEY_MOOD_FEELING = "mood_feeling"
        const val KEY_WEATHER_LINE = "weather_line"
        const val KEY_QUOTE_TEXT = "quote_text"
        const val KEY_QUOTE_AUTHOR = "quote_author"
    }
}
