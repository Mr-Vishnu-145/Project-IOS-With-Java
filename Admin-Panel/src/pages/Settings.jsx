import { useCallback, useEffect, useState } from 'react';
import { AlertCircle, CheckCircle2, RotateCcw, Save } from 'lucide-react';
import ConfirmDialog from '../components/ConfirmDialog';
import { extractErrorMessage } from '../services/api';
import { getGlobalSettings, resetGlobalSettings, updateGlobalSettings } from '../services/adminService';
import { formatDateTime } from '../utils/formatters';

export default function Settings() {
  const [form, setForm] = useState({
    defaultWeeklyGoal: 3,
    minWeeklyGoal: 1,
    maxWeeklyGoal: 7,
    achievementsEnabled: true,
    memoriesEnabled: true,
    calmCornerEnabled: true,
    maintenanceBanner: '',
  });
  const [meta, setMeta] = useState({ updatedBy: null, updatedAt: null });
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [resetOpen, setResetOpen] = useState(false);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const loadSettings = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await getGlobalSettings();
      setForm({
        defaultWeeklyGoal: data.defaultWeeklyGoal,
        minWeeklyGoal: data.minWeeklyGoal,
        maxWeeklyGoal: data.maxWeeklyGoal,
        achievementsEnabled: data.achievementsEnabled,
        memoriesEnabled: data.memoriesEnabled,
        calmCornerEnabled: data.calmCornerEnabled,
        maintenanceBanner: data.maintenanceBanner || '',
      });
      setMeta({ updatedBy: data.updatedBy, updatedAt: data.updatedAt });
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load application settings.'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadSettings();
  }, [loadSettings]);

  const handleSave = async (e) => {
    e.preventDefault();
    setError('');
    setNotice('');
    const minG = Number(form.minWeeklyGoal);
    const maxG = Number(form.maxWeeklyGoal);
    const defG = Number(form.defaultWeeklyGoal);

    if (minG > maxG) {
      setError('Minimum weekly goal cannot exceed maximum weekly goal.');
      return;
    }
    if (defG < minG || defG > maxG) {
      setError('Default weekly goal must fall between minimum and maximum weekly goals.');
      return;
    }

    setSaving(true);
    try {
      const saved = await updateGlobalSettings({
        defaultWeeklyGoal: defG,
        minWeeklyGoal: minG,
        maxWeeklyGoal: maxG,
        achievementsEnabled: form.achievementsEnabled,
        memoriesEnabled: form.memoriesEnabled,
        calmCornerEnabled: form.calmCornerEnabled,
        maintenanceBanner: form.maintenanceBanner.trim() || null,
      });
      setMeta({ updatedBy: saved.updatedBy, updatedAt: saved.updatedAt });
      setNotice('Global settings saved and synced to /api/content/config.');
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to save global settings.'));
    } finally {
      setSaving(false);
    }
  };

  const handleReset = async () => {
    setSaving(true);
    setError('');
    setNotice('');
    try {
      const defaults = await resetGlobalSettings();
      setForm({
        defaultWeeklyGoal: defaults.defaultWeeklyGoal,
        minWeeklyGoal: defaults.minWeeklyGoal,
        maxWeeklyGoal: defaults.maxWeeklyGoal,
        achievementsEnabled: defaults.achievementsEnabled,
        memoriesEnabled: defaults.memoriesEnabled,
        calmCornerEnabled: defaults.calmCornerEnabled,
        maintenanceBanner: defaults.maintenanceBanner || '',
      });
      setMeta({ updatedBy: defaults.updatedBy, updatedAt: defaults.updatedAt });
      setResetOpen(false);
      setNotice('Global settings restored to safe defaults.');
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to reset settings.'));
      setResetOpen(false);
    } finally {
      setSaving(false);
    }
  };

  if (loading) {
    return <div className="card-surface p-8 text-center text-sm text-slate-500">Loading settings...</div>;
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Application Settings
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Configure weekly journaling defaults, module availability, and optional announcement banners.
          </p>
        </div>
        <button type="button" onClick={() => setResetOpen(true)} className="btn-secondary">
          <RotateCcw className="h-4 w-4" />
          Reset Safe Defaults
        </button>
      </div>

      {notice && (
        <div className="flex items-center gap-2 rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-sm text-emerald-700 dark:border-emerald-800 dark:bg-emerald-950/40 dark:text-emerald-300">
          <CheckCircle2 className="h-4 w-4 shrink-0" />
          <span>{notice}</span>
        </div>
      )}

      {error && (
        <div className="flex items-center gap-2 rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      <form onSubmit={handleSave} className="card-surface space-y-6 p-6">
        <div>
          <h2 className="text-base font-semibold text-slate-900 dark:text-white">
            Weekly Reflection Goals (Days / Week)
          </h2>
          <p className="mt-0.5 text-xs text-slate-500 dark:text-slate-400">
            Bounds are validated between 1 and 7 days per week.
          </p>
          <div className="mt-4 grid gap-4 sm:grid-cols-3">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                Minimum Goal
              </label>
              <input
                type="number"
                min={1}
                max={7}
                value={form.minWeeklyGoal}
                onChange={(e) => setForm({ ...form, minWeeklyGoal: e.target.value })}
                className="input-control"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                Default Goal
              </label>
              <input
                type="number"
                min={1}
                max={7}
                value={form.defaultWeeklyGoal}
                onChange={(e) => setForm({ ...form, defaultWeeklyGoal: e.target.value })}
                className="input-control"
              />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                Maximum Goal
              </label>
              <input
                type="number"
                min={1}
                max={7}
                value={form.maxWeeklyGoal}
                onChange={(e) => setForm({ ...form, maxWeeklyGoal: e.target.value })}
                className="input-control"
              />
            </div>
          </div>
        </div>

        <div className="border-t border-slate-200/80 pt-5 dark:border-slate-800">
          <h2 className="text-base font-semibold text-slate-900 dark:text-white">
            User App Feature Toggles
          </h2>
          <div className="mt-4 grid gap-3 sm:grid-cols-3">
            {[
              { key: 'achievementsEnabled', label: 'Achievements & Streaks' },
              { key: 'memoriesEnabled', label: 'Memories & On This Day' },
              { key: 'calmCornerEnabled', label: 'Calm Corner Module' },
            ].map(({ key, label }) => (
              <label
                key={key}
                className="flex cursor-pointer items-center justify-between rounded-xl border border-slate-200 px-4 py-3 dark:border-slate-800"
              >
                <span className="text-sm font-medium text-slate-700 dark:text-slate-200">{label}</span>
                <input
                  type="checkbox"
                  checked={Boolean(form[key])}
                  onChange={(e) => setForm({ ...form, [key]: e.target.checked })}
                  className="h-4 w-4 rounded border-slate-300 text-brand-600 focus:ring-brand-500"
                />
              </label>
            ))}
          </div>
        </div>

        <div className="border-t border-slate-200/80 pt-5 dark:border-slate-800">
          <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
            Optional In-App Notice Banner (Published to /api/content/config)
          </label>
          <input
            type="text"
            maxLength={280}
            value={form.maintenanceBanner}
            onChange={(e) => setForm({ ...form, maintenanceBanner: e.target.value })}
            placeholder="Leave blank for no banner..."
            className="input-control"
          />
        </div>

        <div className="flex flex-wrap items-center justify-between gap-4 border-t border-slate-200/80 pt-5 dark:border-slate-800">
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Last updated: {formatDateTime(meta.updatedAt)} {meta.updatedBy ? `by ${meta.updatedBy}` : ''}
          </p>
          <button type="submit" disabled={saving} className="btn-primary">
            <Save className="h-4 w-4" />
            {saving ? 'Saving...' : 'Save Global Settings'}
          </button>
        </div>
      </form>

      <ConfirmDialog
        open={resetOpen}
        loading={saving}
        title="Reset Global Settings"
        message="Restore default weekly goals (1–7, default 3), enable all standard features, and clear the maintenance banner?"
        confirmLabel="Reset Defaults"
        onConfirm={handleReset}
        onCancel={() => setResetOpen(false)}
      />
    </div>
  );
}
