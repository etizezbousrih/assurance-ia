import { Navigate, Route, Routes } from 'react-router-dom';
import { useAuth } from './auth.jsx';
import Layout from './components/layout.jsx';
import AdminClaims from './pages/AdminClaims.jsx';
import AdminContracts from './pages/AdminContracts.jsx';
import AdminDashboard from './pages/AdminDashboard.jsx';
import AdminPricing from './pages/AdminPricing.jsx';
import AdminUsers from './pages/AdminUsers.jsx';
import ClaimDetail from './pages/ClaimDetail.jsx';
import ExpertAppointments from './pages/ExpertAppointments.jsx';
import ExpertDashboard from './pages/ExpertDashboard.jsx';
import ExpertInsured from './pages/ExpertInsured.jsx';
import ExpertProfile from './pages/ExpertProfile.jsx';
import JournauxView from './pages/JournauxView.jsx';
import Login from './pages/login.jsx';
import Register from './pages/register.jsx';

const home = (role) => (role === 'admin' ? '/admin' : '/expert');

function RequireRole({ role, children }) {
  const { user } = useAuth();
  if (!user) return <Navigate to="/login" replace />;
  if (user.role !== role) return <Navigate to={home(user.role)} replace />;
  return children;
}

export default function App() {
  const { user, refreshUser } = useAuth();

  return (
    <Routes>
      {/* Pages publiques : sans Layout */}
      <Route path="/login" element={<Login />} />
      <Route path="/inscription" element={<Register />} />

      {/* Espace connecté : avec Layout */}
      <Route element={<Layout />}>
        <Route
          path="/expert"
          element={
            <RequireRole role="expert">
              <ExpertDashboard />
            </RequireRole>
          }
        />
        <Route
          path="/expert/appointments"
          element={
            <RequireRole role="expert">
              <ExpertAppointments />
            </RequireRole>
          }
        />
        <Route
          path="/expert/assures"
          element={
            <RequireRole role="expert">
              <ExpertInsured />
            </RequireRole>
          }
        />
        <Route
          path="/expert/profil"
          element={
            <RequireRole role="expert">
              <ExpertProfile user={user} onUserUpdated={refreshUser} />
            </RequireRole>
          }
        />
        <Route
          path="/expert/claims/:id"
          element={
            <RequireRole role="expert">
              <ClaimDetail />
            </RequireRole>
          }
        />

        <Route
          path="/admin"
          element={
            <RequireRole role="admin">
              <AdminDashboard />
            </RequireRole>
          }
        />
        <Route
          path="/admin/profil"
          element={
            <RequireRole role="admin">
              <ExpertProfile user={user} onUserUpdated={refreshUser} />
            </RequireRole>
          }
        />
        <Route
          path="/admin/claims"
          element={
            <RequireRole role="admin">
              <AdminClaims />
            </RequireRole>
          }
        />
        <Route
          path="/admin/claims/:id"
          element={
            <RequireRole role="admin">
              <ClaimDetail />
            </RequireRole>
          }
        />
        <Route
          path="/admin/users"
          element={
            <RequireRole role="admin">
              <AdminUsers />
            </RequireRole>
          }
        />
        <Route
          path="/admin/contracts"
          element={
            <RequireRole role="admin">
              <AdminContracts />
            </RequireRole>
          }
        />
        <Route
          path="/admin/pricing"
          element={
            <RequireRole role="admin">
              <AdminPricing />
            </RequireRole>
          }
        />
        <Route
          path="/admin/journaux"
          element={
            <RequireRole role="admin">
              <JournauxView />
            </RequireRole>
          }
        />
      </Route>

      <Route
        path="*"
        element={<Navigate to={user ? home(user.role) : '/login'} replace />}
      />
    </Routes>
  );
}