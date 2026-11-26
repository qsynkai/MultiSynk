package com.focusbudget.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

class BudgetWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            // This runs inside the app process; a failure here must never take the app down.
            try {
                updateAppWidget(context, appWidgetManager, appWidgetId)
            } catch (e: Exception) {
                Log.e("BudgetWidget", "Widget update failed", e)
            }
        }
    }

    companion object {
        // Tab indexes must match _screens in lib/app.dart:
        // 0 Home, 1 Finanças, 2 Cartões, 3 Planejamento, 4 Veículos, 5 Tarefas, 6 Studio.
        private const val ROUTE_HOME = "multisynk://tab/0"
        private const val ROUTE_FINANCE = "multisynk://tab/1"
        private const val ROUTE_CARDS = "multisynk://tab/2"
        private const val ROUTE_PLANNING = "multisynk://tab/3"
        private const val ROUTE_TASKS = "multisynk://tab/5"
        private const val ROUTE_FIORINO = "multisynk://fiorino"
        private val ROUTES = listOf(ROUTE_HOME, ROUTE_FINANCE, ROUTE_CARDS, ROUTE_PLANNING, ROUTE_TASKS, ROUTE_FIORINO)

        private val PAY_ROWS = intArrayOf(R.id.widget_pay_1, R.id.widget_pay_2, R.id.widget_pay_3, R.id.widget_pay_4)
        private val PAY_DATE = intArrayOf(R.id.widget_pay_1_date, R.id.widget_pay_2_date, R.id.widget_pay_3_date, R.id.widget_pay_4_date)
        private val PAY_TITLE = intArrayOf(R.id.widget_pay_1_title, R.id.widget_pay_2_title, R.id.widget_pay_3_title, R.id.widget_pay_4_title)
        private val PAY_WHEN = intArrayOf(R.id.widget_pay_1_when, R.id.widget_pay_2_when, R.id.widget_pay_3_when, R.id.widget_pay_4_when)
        private val PAY_AMOUNT = intArrayOf(R.id.widget_pay_1_amount, R.id.widget_pay_2_amount, R.id.widget_pay_3_amount, R.id.widget_pay_4_amount)

        private val RED = Color.parseColor("#FFF87171")
        private val YELLOW = Color.parseColor("#FFFACC15")
        private val MUTED = Color.parseColor("#99FFFFFF")

        // Plain PendingIntent instead of HomeWidgetLaunchIntent, which sets a background-activity
        // start option that newer Android versions reject. Action/data still match what the
        // home_widget plugin reads in Dart.
        private fun launchIntent(context: Context, uri: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
                data = Uri.parse(uri)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            return PendingIntent.getActivity(
                context, ROUTES.indexOf(uri) + 1, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun startOfToday(): Long = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis

        /** Days from today to [isoDate] (yyyy-MM-dd); negative when overdue. Null if unparseable. */
        private fun daysUntil(isoDate: String): Int? = try {
            val due = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(isoDate) ?: return null
            Math.round((due.time - startOfToday()).toDouble() / TimeUnit.DAYS.toMillis(1)).toInt()
        } catch (e: Exception) {
            null
        }

        private fun whenLabel(days: Int, isCard: Boolean): String = when {
            days < -1 -> "Atrasada há ${-days} dias"
            days == -1 -> "Venceu ontem"
            days == 0 -> "Vence HOJE"
            days == 1 -> "Vence amanhã"
            else -> "Em $days dias"
        } + if (isCard) " · fatura" else ""

        fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
            val data = HomeWidgetPlugin.getData(context)
            fun str(key: String, default: String = "") = data.getString(key, default) ?: default

            val views = RemoteViews(context.packageName, R.layout.budget_widget)
            val ptBr = Locale("pt", "BR")

            val dateStr = SimpleDateFormat("EEE, dd/MM", ptBr).format(Date()).replaceFirstChar { it.uppercase() }
            views.setTextViewText(R.id.widget_date, dateStr)

            // Hero
            views.setTextViewText(R.id.widget_budget, str("weekly_budget", "R$ 0,00"))
            views.setInt(
                R.id.widget_hero, "setBackgroundResource",
                if (str("budget_negative") == "1") R.drawable.widget_hero_bg_negative else R.drawable.widget_hero_bg
            )
            val available = str("available")
            views.setTextViewText(R.id.widget_available, if (available.isEmpty()) "" else "Saldo do mês: $available")
            val fixed = str("pending_fixed")
            views.setTextViewText(R.id.widget_fixed, fixed)
            views.setViewVisibility(R.id.widget_fixed, if (fixed.isEmpty()) View.GONE else View.VISIBLE)

            // Stats
            views.setTextViewText(R.id.widget_receivables, str("receivables", "R$ 0,00"))
            views.setTextViewText(R.id.widget_expenses, str("month_expenses", "R$ 0,00"))
            val fiorino = str("fiorino_today")
            views.setTextViewText(R.id.widget_fiorino, if (fiorino.isEmpty()) "lançar ›" else fiorino)

            // A pagar — countdown computed now, from the stored due dates.
            val dayMonth = SimpleDateFormat("dd/MM", ptBr)
            val iso = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            var shown = 0
            var overdue = 0
            for (i in PAY_ROWS.indices) {
                val n = i + 1
                val title = str("pay_${n}_title")
                val due = str("pay_${n}_due")
                val days = if (due.isEmpty()) null else daysUntil(due)
                if (title.isEmpty() || days == null) {
                    views.setViewVisibility(PAY_ROWS[i], View.GONE)
                    continue
                }
                shown++
                if (days < 0) overdue++
                val isCard = str("pay_${n}_card") == "1"
                val chipText = try { dayMonth.format(iso.parse(due)!!) } catch (e: Exception) { due }
                views.setViewVisibility(PAY_ROWS[i], View.VISIBLE)
                views.setTextViewText(PAY_DATE[i], chipText)
                views.setInt(
                    PAY_DATE[i], "setBackgroundResource",
                    when {
                        days <= 2 -> R.drawable.widget_chip_danger
                        days <= 7 -> R.drawable.widget_chip_warning
                        else -> R.drawable.widget_chip_neutral
                    }
                )
                views.setTextViewText(PAY_TITLE[i], title)
                views.setTextViewText(PAY_WHEN[i], whenLabel(days, isCard))
                views.setTextColor(PAY_WHEN[i], if (days <= 2) RED else if (days <= 7) YELLOW else MUTED)
                views.setTextViewText(PAY_AMOUNT[i], str("pay_${n}_amount"))
            }
            views.setViewVisibility(R.id.widget_pay_empty, if (shown == 0) View.VISIBLE else View.GONE)
            val total = str("pay_count").toIntOrNull() ?: shown
            val more = if (total > shown) "+${total - shown} · " else ""
            views.setTextViewText(
                R.id.widget_pay_summary,
                when {
                    shown == 0 -> ""
                    overdue > 0 -> "$more$overdue atrasada${if (overdue > 1) "s" else ""} · 7 dias: ${str("pay_week_total")}"
                    else -> "${more}7 dias: ${str("pay_week_total")}"
                }
            )

            // Tasks
            val taskIds = intArrayOf(R.id.widget_task_1, R.id.widget_task_2, R.id.widget_task_3)
            val tasks = listOf(str("task_1"), str("task_2"), str("task_3"))
            if (tasks.all { it.isEmpty() }) {
                views.setTextViewText(R.id.widget_task_1, "Nenhuma tarefa pendente ✓")
                views.setViewVisibility(R.id.widget_task_1, View.VISIBLE)
                views.setViewVisibility(R.id.widget_task_2, View.GONE)
                views.setViewVisibility(R.id.widget_task_3, View.GONE)
            } else {
                tasks.forEachIndexed { i, title ->
                    views.setTextViewText(taskIds[i], "•  $title")
                    views.setViewVisibility(taskIds[i], if (title.isEmpty()) View.GONE else View.VISIBLE)
                }
            }

            val updated = str("updated_at")
            views.setTextViewText(R.id.widget_updated, if (updated.isEmpty()) "Abra o app para carregar" else "Dados de $updated")

            fun open(uri: String) = launchIntent(context, uri)
            views.setOnClickPendingIntent(R.id.widget_root, open(ROUTE_HOME))
            views.setOnClickPendingIntent(R.id.widget_bills_box, open(ROUTE_PLANNING))
            views.setOnClickPendingIntent(R.id.widget_tasks_box, open(ROUTE_TASKS))
            views.setOnClickPendingIntent(R.id.widget_btn_expense, open(ROUTE_FINANCE))
            views.setOnClickPendingIntent(R.id.widget_btn_cards, open(ROUTE_CARDS))
            views.setOnClickPendingIntent(R.id.widget_btn_fiorino, open(ROUTE_FIORINO))
            views.setOnClickPendingIntent(R.id.widget_btn_tasks, open(ROUTE_TASKS))

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
