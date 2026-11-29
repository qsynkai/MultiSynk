package com.focusbudget.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StrikethroughSpan
import android.text.style.StyleSpan
import android.util.Log
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** "Semana" widget: a Monday..Sunday board of the weekly planner (tasks, appointments, shopping). */
class WeekWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            try {
                update(context, appWidgetManager, id)
            } catch (e: Exception) {
                Log.e("WeekWidget", "Widget update failed", e)
            }
        }
    }

    companion object {
        private val COLS = intArrayOf(R.id.week_col_0, R.id.week_col_1, R.id.week_col_2, R.id.week_col_3, R.id.week_col_4, R.id.week_col_5, R.id.week_col_6)
        private val LABELS = intArrayOf(R.id.week_label_0, R.id.week_label_1, R.id.week_label_2, R.id.week_label_3, R.id.week_label_4, R.id.week_label_5, R.id.week_label_6)
        private val NUMS = intArrayOf(R.id.week_num_0, R.id.week_num_1, R.id.week_num_2, R.id.week_num_3, R.id.week_num_4, R.id.week_num_5, R.id.week_num_6)
        private val ITEMS = intArrayOf(R.id.week_items_0, R.id.week_items_1, R.id.week_items_2, R.id.week_items_3, R.id.week_items_4, R.id.week_items_5, R.id.week_items_6)
        private val DAY_NAMES = arrayOf("SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM")

        private val TEXT = Color.parseColor("#FFECF1F3")
        private val MUTED = Color.parseColor("#FF63727A")
        private val VIOLET = Color.parseColor("#FFB4A9FF")
        private val INFO = Color.parseColor("#FF52C6DB")
        private val WARN = Color.parseColor("#FFF0B44C")

        private fun launch(context: Context, uri: String, code: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
                data = Uri.parse(uri)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            return PendingIntent.getActivity(context, 100 + code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        private fun kindColor(kind: String) = when (kind) {
            "compromisso" -> INFO
            "compra" -> WARN
            else -> VIOLET
        }

        fun update(context: Context, manager: AppWidgetManager, widgetId: Int) {
            val prefs = HomeWidgetPlugin.getData(context)
            val data = try { JSONObject(prefs.getString("week_json", "{}") ?: "{}") } catch (e: Exception) { JSONObject() }
            val views = RemoteViews(context.packageName, R.layout.week_widget)
            val key = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val short = SimpleDateFormat("dd/MM", Locale.US)

            val today = Calendar.getInstance()
            val todayKey = key.format(today.time)
            val monday = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 12)
                val dow = get(Calendar.DAY_OF_WEEK) // Sunday=1 .. Saturday=7
                add(Calendar.DAY_OF_YEAR, -((dow + 5) % 7))
            }
            val sunday = (monday.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 6) }
            var open = 0

            for (i in 0 until 7) {
                val day = (monday.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, i) }
                val dKey = key.format(day.time)
                val isToday = dKey == todayKey
                views.setTextViewText(LABELS[i], DAY_NAMES[i])
                views.setTextViewText(NUMS[i], day.get(Calendar.DAY_OF_MONTH).toString())
                views.setTextColor(NUMS[i], if (isToday) VIOLET else TEXT)
                views.setInt(COLS[i], "setBackgroundResource", if (isToday) R.drawable.week_day_today_bg else R.drawable.week_day_bg)

                val sb = SpannableStringBuilder()
                val arr = data.optJSONArray(dKey)
                if (arr == null || arr.length() == 0) {
                    sb.append("—")
                    sb.setSpan(ForegroundColorSpan(MUTED), 0, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                } else {
                    for (j in 0 until arr.length()) {
                        val o = arr.getJSONObject(j)
                        val done = o.optBoolean("d", false)
                        if (!done) open++
                        if (sb.isNotEmpty()) sb.append("\n")
                        val start = sb.length
                        sb.append("• ")
                        sb.setSpan(ForegroundColorSpan(if (done) MUTED else kindColor(o.optString("k"))), start, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                        val textStart = sb.length
                        val time = o.optString("h", "")
                        if (time.isNotEmpty() && time != "null") {
                            sb.append(time).append(" ")
                            sb.setSpan(StyleSpan(Typeface.BOLD), textStart, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                        }
                        sb.append(o.optString("t"))
                        if (done) {
                            sb.setSpan(StrikethroughSpan(), textStart, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                            sb.setSpan(ForegroundColorSpan(MUTED), textStart, sb.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                        }
                    }
                }
                views.setTextViewText(ITEMS[i], sb)
                views.setOnClickPendingIntent(COLS[i], launch(context, "multisynk://week/add/$dKey", i))
            }

            val count = if (open == 0) "tudo feito" else if (open == 1) "1 pendente" else "$open pendentes"
            views.setTextViewText(R.id.week_range, "${short.format(monday.time)} – ${short.format(sunday.time)} · $count")
            views.setOnClickPendingIntent(R.id.week_root, launch(context, "multisynk://tab/5", 8))
            views.setOnClickPendingIntent(R.id.week_add, launch(context, "multisynk://week/add/$todayKey", 9))
            manager.updateAppWidget(widgetId, views)
        }
    }
}
