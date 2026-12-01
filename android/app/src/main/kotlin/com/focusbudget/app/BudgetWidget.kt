package com.focusbudget.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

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

        fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
            val prefs = HomeWidgetPlugin.getData(context)
            fun str(key: String, default: String = "") = prefs.getString(key, default) ?: default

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
            views.setTextViewText(R.id.widget_until, str("week_until"))
            // Small "em caixa" line under the big number (shown even when the week is negative).
            val cash = str("cash")
            views.setTextViewText(R.id.widget_cash, cash)
            views.setTextColor(R.id.widget_cash, android.graphics.Color.parseColor(if (str("cash_negative") == "1") "#FFF0716A" else "#FF9BA8AE"))
            views.setViewVisibility(R.id.widget_cash, if (cash.isEmpty()) View.GONE else View.VISIBLE)
            // Month meter: progress = spent + fixed to pay, secondary = + reserve, rest = free.
            val used = str("meter_used").toIntOrNull() ?: -1
            val reserveEnd = str("meter_reserve").toIntOrNull() ?: -1
            if (used < 0) {
                views.setViewVisibility(R.id.widget_meter, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_meter, View.VISIBLE)
                views.setProgressBar(R.id.widget_meter, 100, used.coerceIn(0, 100), false)
                views.setInt(R.id.widget_meter, "setSecondaryProgress", reserveEnd.coerceIn(0, 100))
            }
            val available = str("available")
            val reserve = str("reserve")
            views.setTextViewText(
                R.id.widget_available,
                when {
                    available.isEmpty() -> ""
                    reserve.isEmpty() -> "Livre no mês $available"
                    else -> "Livre no mês $available\nreserva $reserve"
                }
            )
            val fixed = str("pending_fixed")
            views.setTextViewText(R.id.widget_fixed, fixed)
            views.setViewVisibility(R.id.widget_fixed, if (fixed.isEmpty()) View.GONE else View.VISIBLE)

            // Stats
            views.setTextViewText(R.id.widget_receivables, str("receivables", "R$ 0,00"))
            views.setTextViewText(R.id.widget_expenses, str("month_expenses", "R$ 0,00"))
            val fiorino = str("fiorino_today")
            views.setTextViewText(R.id.widget_fiorino, if (fiorino.isEmpty()) "lançar" else fiorino)

            // A pagar — scrollable list fed by PaymentsWidgetService (countdown computed there).
            val serviceIntent = Intent(context, PaymentsWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            @Suppress("DEPRECATION")
            views.setRemoteAdapter(R.id.widget_pay_list, serviceIntent)
            views.setEmptyView(R.id.widget_pay_list, R.id.widget_pay_empty)
            val total = str("pay_count").toIntOrNull() ?: 0
            val overdue = str("pay_overdue").toIntOrNull() ?: 0
            val week = str("pay_week_total")
            views.setTextViewText(
                R.id.widget_pay_summary,
                when {
                    total == 0 -> ""
                    overdue > 0 -> "$overdue atrasada${if (overdue > 1) "s" else ""} · 7 dias $week"
                    else -> "7 dias: $week"
                }
            )
            // Row taps: the template must be mutable so each row's fill-in intent can be merged.
            val rowTemplate = PendingIntent.getActivity(
                context, 100,
                Intent(context, MainActivity::class.java).apply {
                    action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
                    data = Uri.parse(ROUTE_PLANNING)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            )
            views.setPendingIntentTemplate(R.id.widget_pay_list, rowTemplate)

            // Próximo vencimento (highlight) — countdown computed now from the stored date.
            val nextTitle = str("next_title")
            val nextDue = str("next_due")
            val iso = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val nextDate = try { if (nextDue.isEmpty()) null else iso.parse(nextDue) } catch (e: Exception) { null }
            if (nextTitle.isEmpty() || nextDate == null) {
                views.setTextViewText(R.id.widget_next_day, "✓")
                views.setTextViewText(R.id.widget_next_month, "")
                views.setTextViewText(R.id.widget_next_title, "Nada a pagar")
                views.setTextViewText(R.id.widget_next_amount, "")
                views.setTextViewText(R.id.widget_next_when, "nos próximos 2 meses")
                views.setInt(R.id.widget_next_box, "setBackgroundResource", R.drawable.widget_chip_ok)
            } else {
                val today = java.util.Calendar.getInstance().apply {
                    set(java.util.Calendar.HOUR_OF_DAY, 0); set(java.util.Calendar.MINUTE, 0)
                    set(java.util.Calendar.SECOND, 0); set(java.util.Calendar.MILLISECOND, 0)
                }.timeInMillis
                val days = Math.round((nextDate.time - today).toDouble() / 86_400_000.0).toInt()
                views.setTextViewText(R.id.widget_next_day, SimpleDateFormat("dd", ptBr).format(nextDate))
                views.setTextViewText(
                    R.id.widget_next_month,
                    SimpleDateFormat("MMM", ptBr).format(nextDate).replace(".", "") + "\n" +
                        SimpleDateFormat("EEE", ptBr).format(nextDate).replace(".", "")
                )
                views.setTextViewText(R.id.widget_next_title, nextTitle)
                views.setTextViewText(R.id.widget_next_amount, str("next_amount"))
                views.setTextViewText(
                    R.id.widget_next_when,
                    when {
                        days < -1 -> "Atrasada há ${-days} dias"
                        days == -1 -> "Venceu ontem"
                        days == 0 -> "Vence HOJE"
                        days == 1 -> "Vence amanhã"
                        else -> "Em $days dias"
                    } + if (str("next_card") == "1") " · fatura" else ""
                )
                views.setTextColor(
                    R.id.widget_next_when,
                    android.graphics.Color.parseColor(if (days <= 2) "#FFF0716A" else if (days <= 7) "#FFF0B44C" else "#FF9BA8AE")
                )
                views.setInt(
                    R.id.widget_next_box, "setBackgroundResource",
                    if (days <= 2) R.drawable.widget_chip_danger else if (days <= 7) R.drawable.widget_chip_warning else R.drawable.widget_chip_neutral
                )
            }

            // Top task (one line)
            val task = str("task_1")
            views.setViewVisibility(R.id.widget_task_1, if (task.isEmpty()) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.widget_task_1, "Prioridade: $task")

            val updated = str("updated_at")
            views.setTextViewText(R.id.widget_updated, if (updated.isEmpty()) "Abra o app para carregar" else "Dados de $updated")

            fun open(uri: String) = launchIntent(context, uri)
            views.setOnClickPendingIntent(R.id.widget_root, open(ROUTE_HOME))
            views.setOnClickPendingIntent(R.id.widget_bills_box, open(ROUTE_PLANNING))
            views.setOnClickPendingIntent(R.id.widget_tasks_box, open(ROUTE_FINANCE))
            views.setOnClickPendingIntent(R.id.widget_next_box, open(ROUTE_PLANNING))
            views.setOnClickPendingIntent(R.id.widget_task_1, open(ROUTE_TASKS))
            views.setOnClickPendingIntent(R.id.widget_btn_expense, open(ROUTE_FINANCE))
            views.setOnClickPendingIntent(R.id.widget_btn_cards, open(ROUTE_CARDS))
            views.setOnClickPendingIntent(R.id.widget_btn_fiorino, open(ROUTE_FIORINO))
            views.setOnClickPendingIntent(R.id.widget_btn_tasks, open(ROUTE_TASKS))

            appWidgetManager.updateAppWidget(appWidgetId, views)
            @Suppress("DEPRECATION")
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.widget_pay_list)
        }
    }
}
