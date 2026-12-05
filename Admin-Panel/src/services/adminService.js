import api from './api';

export async function getDashboardStats(params = {}) {
  const { data } = await api.get('/admin/dashboard', { params });
  return data;
}

export async function getAnalyticsReport(params = {}) {
  const { data } = await api.get('/admin/analytics', { params });
  return data;
}

export async function getUsers(params = {}) {
  const { data } = await api.get('/admin/users', { params });
  return data;
}

export async function updateUserStatus(id, payload) {
  const { data } = await api.patch(`/admin/users/${id}/status`, payload);
  return data;
}

export async function deleteUserAccount(id) {
  await api.delete(`/admin/users/${id}`);
}

export async function getPrompts(params = {}) {
  const { data } = await api.get('/admin/prompts', { params });
  return data;
}

export async function createPrompt(payload) {
  const { data } = await api.post('/admin/prompts', payload);
  return data;
}

export async function updatePrompt(id, payload) {
  const { data } = await api.put(`/admin/prompts/${id}`, payload);
  return data;
}

export async function updatePromptStatus(id, status) {
  const { data } = await api.patch(`/admin/prompts/${id}/status`, { status });
  return data;
}

export async function deletePrompt(id) {
  await api.delete(`/admin/prompts/${id}`);
}

export async function getCalmActivities(params = {}) {
  const { data } = await api.get('/admin/calm', { params });
  return data;
}

export async function createCalmActivity(payload) {
  const { data } = await api.post('/admin/calm', payload);
  return data;
}

export async function updateCalmActivity(id, payload) {
  const { data } = await api.put(`/admin/calm/${id}`, payload);
  return data;
}

export async function updateCalmStatus(id, status) {
  const { data } = await api.patch(`/admin/calm/${id}/status`, { status });
  return data;
}

export async function deleteCalmActivity(id) {
  await api.delete(`/admin/calm/${id}`);
}

export async function getGlobalSettings() {
  const { data } = await api.get('/admin/settings');
  return data;
}

export async function updateGlobalSettings(payload) {
  const { data } = await api.put('/admin/settings', payload);
  return data;
}

export async function resetGlobalSettings() {
  const { data } = await api.post('/admin/settings/reset');
  return data;
}

export async function getAuditLogs(params = {}) {
  const { data } = await api.get('/admin/audit-logs', { params });
  return data;
}
