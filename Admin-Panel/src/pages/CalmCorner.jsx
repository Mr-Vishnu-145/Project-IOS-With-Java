import { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  Archive,
  CheckCircle2,
  Clock,
  Edit3,
  Globe,
  Plus,
  Search,
  ShieldCheck,
  Trash2,
  Wind,
  X,
} from 'lucide-react';
import ConfirmDialog from '../components/ConfirmDialog';
import EmptyState from '../components/EmptyState';
import Pagination from '../components/Pagination';
import StatusBadge from '../components/StatusBadge';
import { extractErrorMessage } from '../services/api';
import {
  createCalmActivity,
  deleteCalmActivity,
  getCalmActivities,
  updateCalmActivity,
  updateCalmStatus,
} from '../services/adminService';
import { formatDuration } from '../utils/formatters';

const ACTIVITY_TYPES = ['Breathing', 'Grounding', 'Mindfulness', 'Gratitude', 'Education'];

const EMPTY_FORM = {
  activityType: 'Breathing',
  title: '',
  instructions: '',
  durationSeconds: 120,
  educationalNote: '',
  status: 'Draft',
  displayOrder: 0,
};

export default function CalmCorner() {
  const [query, setQuery] = useState('');
  const [typeFilter, setTypeFilter] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [page, setPage] = useState(0);

  const [pageData, setPageData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const [modalOpen, setModalOpen] = useState(false);
  const [editingItem, setEditingItem] = useState(null);
  const [form, setForm] = useState(EMPTY_FORM);
  const [formError, setFormError] = useState('');
  const [saving, setSaving] = useState(false);

  const [deleteTarget, setDeleteTarget] = useState(null);
  const [deleting, setDeleting] = useState(false);

  const loadActivities = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const response = await getCalmActivities({
        query: query.trim() || undefined,
        type: typeFilter || undefined,
        status: statusFilter || undefined,
        page,
        size: 10,
      });
      setPageData(response);
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to load Calm Corner exercises.'));
    } finally {
      setLoading(false);
    }
  }, [query, typeFilter, statusFilter, page]);

  useEffect(() => {
    loadActivities();
  }, [loadActivities]);

  const openCreateModal = () => {
    setEditingItem(null);
    setForm(EMPTY_FORM);
    setFormError('');
    setNotice('');
    setModalOpen(true);
  };

  const openEditModal = (item) => {
    setEditingItem(item);
    setForm({
      activityType: item.activityType,
      title: item.title,
      instructions: item.instructions,
      durationSeconds: item.durationSeconds,
      educationalNote: item.educationalNote || '',
      status: item.status,
      displayOrder: item.displayOrder ?? 0,
    });
    setFormError('');
    setNotice('');
    setModalOpen(true);
  };

  const handleSave = async (e) => {
    e.preventDefault();
    setFormError('');
    const seconds = Number(form.durationSeconds);
    if (Number.isNaN(seconds) || seconds < 30 || seconds > 1800) {
      setFormError('Duration must be between 30 and 1800 seconds (30 minutes).');
      return;
    }

    setSaving(true);
    try {
      const payload = {
        activityType: form.activityType,
        title: form.title.trim(),
        instructions: form.instructions.trim(),
        durationSeconds: seconds,
        educationalNote: form.educationalNote.trim() || null,
        status: form.status,
        displayOrder: Number(form.displayOrder) || 0,
      };
      if (editingItem) {
        await updateCalmActivity(editingItem.id, payload);
        setNotice('Calm Corner exercise updated.');
      } else {
        await createCalmActivity(payload);
        setNotice('Calm Corner exercise created.');
      }
      setModalOpen(false);
      await loadActivities();
    } catch (err) {
      setFormError(extractErrorMessage(err, 'Unable to save activity.'));
    } finally {
      setSaving(false);
    }
  };

  const handleStatusChange = async (item, nextStatus) => {
    setError('');
    try {
      await updateCalmStatus(item.id, nextStatus);
      setNotice(`Activity marked as ${nextStatus}. Live on /api/content/calm.`);
      await loadActivities();
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to update activity status.'));
    }
  };

  const handleDeleteConfirm = async () => {
    if (!deleteTarget) return;
    setDeleting(true);
    setError('');
    try {
      await deleteCalmActivity(deleteTarget.id);
      setDeleteTarget(null);
      setNotice('Calm Corner exercise deleted.');
      await loadActivities();
    } catch (err) {
      setError(extractErrorMessage(err, 'Failed to delete activity.'));
      setDeleteTarget(null);
    } finally {
      setDeleting(false);
    }
  };

  const activities = pageData?.content || [];

  return (
    <div className="space-y-6">
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-white">
            Calm Corner Management
          </h1>
          <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">
            Manage breathing exercises, grounding tools, mindfulness routines, and educational notes.
          </p>
        </div>
        <button type="button" onClick={openCreateModal} className="btn-primary">
          <Plus className="h-4 w-4" />
          New Calm Exercise
        </button>
      </div>

      <div className="flex items-start gap-2.5 rounded-xl border border-brand-200 bg-brand-50 px-4 py-3 text-xs text-brand-800 dark:border-brand-800 dark:bg-brand-950/40 dark:text-brand-200">
        <ShieldCheck className="mt-0.5 h-4 w-4 shrink-0 text-brand-600" />
        <span>
          <strong>Wellness Content Guardrail:</strong> Durations must be 30–1800 seconds. Content claiming to
          diagnose, cure, or replace medical treatment is automatically rejected by the backend.
        </span>
      </div>

      {/* Filters */}
      <div className="card-surface grid gap-3 p-4 sm:grid-cols-4">
        <div className="relative sm:col-span-2">
          <Search className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
          <input
            type="search"
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setPage(0);
            }}
            placeholder="Search exercise title or instructions..."
            className="input-control pl-10"
          />
        </div>
        <select
          value={typeFilter}
          onChange={(e) => {
            setTypeFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by activity type"
        >
          <option value="">All Activity Types</option>
          {ACTIVITY_TYPES.map((type) => (
            <option key={type} value={type}>
              {type}
            </option>
          ))}
        </select>
        <select
          value={statusFilter}
          onChange={(e) => {
            setStatusFilter(e.target.value);
            setPage(0);
          }}
          className="input-control"
          aria-label="Filter by status"
        >
          <option value="">All Statuses</option>
          <option value="Draft">Draft</option>
          <option value="Published">Published</option>
          <option value="Archived">Archived</option>
        </select>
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

      <div className="card-surface overflow-hidden">
        {loading && activities.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-500">Loading Calm Corner activities...</div>
        ) : activities.length === 0 ? (
          <div className="p-6">
            <EmptyState
              icon={Wind}
              title="No Calm Corner activities yet"
              description="Add breathing, grounding, mindfulness, or gratitude exercises."
              action={
                <button type="button" onClick={openCreateModal} className="btn-primary">
                  <Plus className="h-4 w-4" />
                  Add First Exercise
                </button>
              }
            />
          </div>
        ) : (
          <div className="divide-y divide-slate-200/80 dark:divide-slate-800">
            {activities.map((item) => (
              <div key={item.id} className="flex flex-col justify-between gap-4 p-4 sm:flex-row sm:items-start">
                <div className="space-y-1.5">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="rounded-lg bg-indigo-50 px-2.5 py-0.5 text-xs font-semibold text-indigo-700 dark:bg-indigo-950/60 dark:text-indigo-300">
                      {item.activityType}
                    </span>
                    <StatusBadge value={item.status} />
                    <span className="inline-flex items-center gap-1 text-xs font-medium text-slate-500 dark:text-slate-400">
                      <Clock className="h-3.5 w-3.5" />
                      {formatDuration(item.durationSeconds)}
                    </span>
                  </div>
                  <h3 className="text-sm font-semibold text-slate-900 dark:text-white">{item.title}</h3>
                  <p className="text-sm text-slate-600 dark:text-slate-300">{item.instructions}</p>
                  {item.educationalNote && (
                    <p className="text-xs italic text-slate-500 dark:text-slate-400">
                      Note: {item.educationalNote}
                    </p>
                  )}
                </div>

                <div className="flex shrink-0 flex-wrap items-center gap-2">
                  {item.status !== 'Published' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Published')}
                      className="btn-secondary px-2.5 py-1 text-xs text-emerald-700 dark:text-emerald-300"
                    >
                      <Globe className="h-3.5 w-3.5" />
                      Publish
                    </button>
                  )}
                  {item.status === 'Published' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Draft')}
                      className="btn-secondary px-2.5 py-1 text-xs"
                    >
                      Unpublish
                    </button>
                  )}
                  {item.status !== 'Archived' && (
                    <button
                      type="button"
                      onClick={() => handleStatusChange(item, 'Archived')}
                      className="btn-secondary px-2.5 py-1 text-xs"
                    >
                      <Archive className="h-3.5 w-3.5" />
                      Archive
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={() => openEditModal(item)}
                    className="rounded-xl p-1.5 text-slate-500 hover:bg-slate-100 hover:text-slate-900 dark:text-slate-400 dark:hover:bg-slate-800"
                    aria-label="Edit activity"
                  >
                    <Edit3 className="h-4 w-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => setDeleteTarget(item)}
                    className="rounded-xl p-1.5 text-rose-600 hover:bg-rose-50 dark:text-rose-400 dark:hover:bg-rose-950/40"
                    aria-label="Delete activity"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}

        <Pagination
          page={pageData?.page || 0}
          totalPages={pageData?.totalPages || 0}
          totalElements={pageData?.totalElements}
          onPageChange={setPage}
        />
      </div>

      {/* Modal */}
      {modalOpen && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-xl rounded-2xl border border-slate-200 bg-white p-6 shadow-xl dark:border-slate-800 dark:bg-slate-900">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-lg font-bold text-slate-900 dark:text-white">
                {editingItem ? 'Edit Calm Exercise' : 'New Calm Exercise'}
              </h2>
              <button
                type="button"
                onClick={() => setModalOpen(false)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800"
              >
                <X className="h-5 w-5" />
              </button>
            </div>

            {formError && (
              <div className="mb-4 flex items-start gap-2 rounded-xl border border-rose-200 bg-rose-50 px-3.5 py-2.5 text-sm text-rose-700 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-300">
                <AlertCircle className="mt-0.5 h-4 w-4 shrink-0" />
                <span>{formError}</span>
              </div>
            )}

            <form onSubmit={handleSave} className="space-y-4">
              <div className="grid gap-4 sm:grid-cols-3">
                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Activity Type
                  </label>
                  <select
                    value={form.activityType}
                    onChange={(e) => setForm({ ...form, activityType: e.target.value })}
                    className="input-control"
                  >
                    {ACTIVITY_TYPES.map((type) => (
                      <option key={type} value={type}>
                        {type}
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Duration (seconds)
                  </label>
                  <input
                    type="number"
                    min={30}
                    max={1800}
                    required
                    value={form.durationSeconds}
                    onChange={(e) => setForm({ ...form, durationSeconds: e.target.value })}
                    className="input-control"
                  />
                </div>

                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Status
                  </label>
                  <select
                    value={form.status}
                    onChange={(e) => setForm({ ...form, status: e.target.value })}
                    className="input-control"
                  >
                    <option value="Draft">Draft</option>
                    <option value="Published">Published</option>
                    <option value="Archived">Archived</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Exercise Title
                </label>
                <input
                  type="text"
                  maxLength={140}
                  required
                  value={form.title}
                  onChange={(e) => setForm({ ...form, title: e.target.value })}
                  placeholder="4-4-6 Calming Breath"
                  className="input-control"
                />
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Instructions
                </label>
                <textarea
                  rows={4}
                  maxLength={3000}
                  required
                  value={form.instructions}
                  onChange={(e) => setForm({ ...form, instructions: e.target.value })}
                  placeholder="Inhale gently for 4 seconds, pause softly for 4 seconds, and exhale slowly for 6 seconds."
                  className="input-control"
                />
              </div>

              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Optional Educational Context
                </label>
                <input
                  type="text"
                  maxLength={600}
                  value={form.educationalNote}
                  onChange={(e) => setForm({ ...form, educationalNote: e.target.value })}
                  placeholder="Longer exhales invite the body to slow down during busy transitions."
                  className="input-control"
                />
              </div>

              <div className="flex justify-end gap-2.5 pt-2">
                <button type="button" onClick={() => setModalOpen(false)} className="btn-secondary">
                  Cancel
                </button>
                <button type="submit" disabled={saving} className="btn-primary">
                  {saving ? 'Saving...' : editingItem ? 'Save Changes' : 'Create Exercise'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        danger
        loading={deleting}
        title="Delete Calm Exercise"
        message={`Delete "${deleteTarget?.title}" permanently?`}
        confirmLabel="Delete Exercise"
        onConfirm={handleDeleteConfirm}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
}
