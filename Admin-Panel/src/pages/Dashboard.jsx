import { useCallback, useEffect, useState } from 'react';
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import {
  Activity,
  AlertCircle,
  BookOpen,
  Calendar,
  FileText,
  Lock,
  RefreshCw,
  ShieldCheck,
  UserCheck,
  Users,
  UserX,
  Wind,
} from 'lucide-react';
import StatCard from '../components/StatCard';
import EmptyState from '../components/EmptyState';
import { extractErrorMessage } from '../services/api';
import { getDashboardStats } from '../services/adminService';
import { defaultDateRange, formatShortDate } from '../utils/formatters';

export default function Dashboard() {
  const initialRange = defaultDateRange(30);
  const [startDate, setStartDate] = useState(initialRange.startDate);
  const [endDate, setEndDate] = useState(initialRange.endDate);
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const loadDashboard = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getDashboardStats({ startDate, endDate });
      setData(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load dashboard metrics.'));
    } finally {
      setLoading(false);
    }
  }, [startDate, endDate]);

  useEffect(() => {
    loadDashboard();
  }, [loadDashboard]);

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Platform Overview
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Live database metrics across accounts, reflections, and published wellness content.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <div className="flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-sm dark:border-slate-800 dark:bg-slate-900">
            <Calendar className="h-4 w-4 text-slate-400" />
            <input
              type="date"
              value={startDate}
              onChange={(e) => setStartDate(e.target.value)}
              className="bg-transparent text-xs font-medium text-slate-700 focus:outline-none dark:text-slate-200"
              aria-label="Start date"
            />
            <span className="text-slate-400">to</span>
            <input
              type="date"
              value={endDate}
              onChange={(e) => setEndDate(e.target.value)}
              className="bg-transparent text-xs font-medium text-slate-700 focus:outline-none dark:text-slate-200"
              aria-label="End date"
            />
          </div>

          <button type="button" onClick={loadDashboard} className="btn-secondary" disabled={loading}>
            <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
            Refresh
          </button>
        </div>
      </div>

      {error && (
        <div className="flex items-center justify-between gap-3 rounded-2xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <div className="flex items-center gap-2">
            <AlertCircle className="h-4 w-4 shrink-0" />
            <span>{error}</span>
          </div>
          <button type="button" onClick={loadDashboard} className="font-semibold underline">
            Retry
          </button>
        </div>
      )}

      {loading && !data ? (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {[...Array(4)].map((_, i) => (
            <div key={i} className="card-surface h-28 animate-pulse bg-slate-100 dark:bg-slate-900" />
          ))}
        </div>
      ) : data ? (
        <>
          {/* Stat Cards */}
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            <StatCard
              title="Total Accounts"
              value={data.totalUsers}
              subtitle={`${data.activeUsers} active · ${data.suspendedUsers} suspended`}
              icon={Users}
              accent="brand"
            />
            <StatCard
              title="Active / Suspended"
              value={`${data.activeUsers} / ${data.suspendedUsers}`}
              subtitle="Account status split"
              icon={data.suspendedUsers > 0 ? UserX : UserCheck}
              accent={data.suspendedUsers > 0 ? 'amber' : 'emerald'}
            />
            <StatCard
              title="Total Journal Entries"
              value={data.totalJournalEntries}
              subtitle={`${data.entriesInRange} logged in selected range`}
              icon={FileText}
              accent="indigo"
            />
            <StatCard
              title="Published Content"
              value={data.publishedPrompts + data.publishedCalmActivities}
              subtitle={`${data.publishedPrompts} prompts · ${data.publishedCalmActivities} calm exercises`}
              icon={BookOpen}
              accent="emerald"
            />
          </div>

          {/* Charts Row */}
          <div className="grid gap-6 lg:grid-cols-2">
            <div className="card-surface p-5">
              <div className="mb-4 flex items-center justify-between">
                <div>
                  <h2 className="text-base font-semibold text-slate-900 dark:text-white">
                    New Account Registrations
                  </h2>
                  <p className="text-xs text-slate-500 dark:text-slate-400">
                    Daily signups between {formatShortDate(data.startDate)} and {formatShortDate(data.endDate)}
                  </p>
                </div>
                <Activity className="h-4 w-4 text-brand-600" />
              </div>
              {data.registrationsOverTime?.length > 0 ? (
                <div className="h-64 w-full">
                  <ResponsiveContainer width="100%" height="100%">
                    <AreaChart data={data.registrationsOverTime}>
                      <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
                      <XAxis dataKey="date" tickFormatter={formatShortDate} tick={{ fontSize: 11 }} />
                      <YAxis allowDecimals={false} tick={{ fontSize: 11 }} />
                      <Tooltip labelFormatter={formatShortDate} />
                      <Area
                        type="monotone"
                        dataKey="count"
                        name="Registrations"
                        stroke="#357e69"
                        fill="#abd5c6"
                        fillOpacity={0.45}
                        strokeWidth={2}
                      />
                    </AreaChart>
                  </ResponsiveContainer>
                </div>
              ) : (
                <EmptyState icon={Users} title="No registrations yet" description="Registrations in the selected range will appear here." />
              )}
            </div>

            <div className="card-surface p-5">
              <div className="mb-4 flex items-center justify-between">
                <div>
                  <h2 className="text-base font-semibold text-slate-900 dark:text-white">
                    Journaling Volume Trend
                  </h2>
                  <p className="text-xs text-slate-500 dark:text-slate-400">
                    Aggregate daily entry counts (private notes never accessed)
                  </p>
                </div>
                <ShieldCheck className="h-4 w-4 text-emerald-600" />
              </div>
              {data.entriesOverTime?.length > 0 ? (
                <div className="h-64 w-full">
                  <ResponsiveContainer width="100%" height="100%">
                    <BarChart data={data.entriesOverTime}>
                      <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" vertical={false} />
                      <XAxis dataKey="date" tickFormatter={formatShortDate} tick={{ fontSize: 11 }} />
                      <YAxis allowDecimals={false} tick={{ fontSize: 11 }} />
                      <Tooltip labelFormatter={formatShortDate} />
                      <Bar dataKey="count" name="Journal Entries" fill="#357e69" radius={[6, 6, 0, 0]} />
                    </BarChart>
                  </ResponsiveContainer>
                </div>
              ) : (
                <EmptyState icon={FileText} title="No journal activity" description="Aggregate daily entry volume will appear here." />
              )}
            </div>
          </div>

          {/* Privacy-Preserving Mood Distribution */}
          <div className="card-surface p-5">
            <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
              <div>
                <h2 className="text-base font-semibold text-slate-900 dark:text-white">
                  Privacy-Preserving Mood Distribution
                </h2>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  Minimum contributor cohort threshold: {data.privacyThreshold} unique users
                </p>
              </div>
              <span className="inline-flex items-center gap-1.5 rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600 dark:bg-slate-800 dark:text-slate-300">
                <Wind className="h-3.5 w-3.5 text-brand-600" />
                {data.totalAuditLogs} audit events logged
              </span>
            </div>

            {data.privacySuppressedSmallGroups ? (
              <div className="flex items-start gap-3 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-800 dark:border-amber-800 dark:bg-amber-950/40 dark:text-amber-300">
                <Lock className="mt-0.5 h-5 w-5 shrink-0" />
                <div>
                  <p className="font-semibold">Small-group breakdown hidden to protect user privacy</p>
                  <p className="mt-0.5 text-xs">
                    Fewer than {data.privacyThreshold} contributors ({data.activeContributorsInRange}) or entries (
                    {data.entriesInRange}) exist in this range. Detailed mood distributions appear automatically once
                    activity crosses the anonymity threshold.
                  </p>
                </div>
              </div>
            ) : data.moodDistribution?.length > 0 ? (
              <div className="h-64 w-full">
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={data.moodDistribution} layout="vertical" margin={{ left: 30 }}>
                    <CartesianGrid strokeDasharray="3 3" stroke="#e2e8f0" horizontal={false} />
                    <XAxis type="number" allowDecimals={false} tick={{ fontSize: 11 }} />
                    <YAxis dataKey="name" type="category" width={100} tick={{ fontSize: 12 }} />
                    <Tooltip formatter={(val, _, item) => [`${val} (${item.payload.percentage}%)`, 'Entries']} />
                    <Bar dataKey="count" fill="#4e9b84" radius={[0, 6, 6, 0]} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
            ) : (
              <EmptyState
                icon={Activity}
                title="No mood entries in selected window"
                description="Try expanding the date range to see aggregated mood distribution."
              />
            )}
          </div>
        </>
      ) : null}
    </div>
  );
}
