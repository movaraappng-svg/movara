import { useCallback, useEffect, useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import { HugeiconsIcon } from '@hugeicons/react';
import {
  ArrowRight01Icon, Building03Icon, Car01Icon, CheckmarkCircle02Icon,
  Home01Icon, Search01Icon, Shield01Icon, UserCircleIcon, Wallet01Icon,
} from '@hugeicons/core-free-icons';
import { supabase, isConfigured } from './supabase.js';
import './admin-dashboard.css';

const money = value => new Intl.NumberFormat('en-NG', { style: 'currency', currency: 'NGN', maximumFractionDigits: 0 }).format(Number(value || 0) / 100);
const dateLabel = value => value ? new Intl.DateTimeFormat('en-NG', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }).format(new Date(value)) : '—';
const modules = [
  { title: 'Ride activity', detail: 'Review trip requests and booking activity', icon: Car01Icon, page: 'rides', tone: 'blue' },
  { title: 'Cargo & courier operations', detail: 'Quote deliveries, assign couriers and review vehicles', icon: UserCircleIcon, page: 'logistics', tone: 'violet' },
  { title: 'Property moderation', detail: 'Review listings before they go live', icon: Home01Icon, page: 'admin-properties', tone: 'green' },
  { title: 'Fare engine', detail: 'Markets, service rates, surge and promotions', icon: Building03Icon, page: 'admin-pricing', tone: 'amber' },
  { title: 'Payments & refunds', detail: 'Payment register and Paystack reconciliation', icon: Wallet01Icon, page: 'admin-finance', tone: 'teal' },
  { title: 'Support & safety', detail: 'Customer tickets and safety reports', icon: Shield01Icon, page: 'admin-support', tone: 'rose' },
  { title: 'Announcements', detail: 'Send in-app updates to customer and partner groups', icon: CheckmarkCircle02Icon, page: 'notifications', tone: 'blue' },
];

export function AdminDashboard({ user, navigate, showToast }) {
  const [access, setAccess] = useState('checking');
  const [loading, setLoading] = useState(true);
  const [metrics, setMetrics] = useState({ users: null, rides: null, homes: null, cargo: null, payments: null });
  const [recentRides, setRecentRides] = useState([]);
  const [tickets, setTickets] = useState([]);
  const [safety, setSafety] = useState([]);
  const [query, setQuery] = useState('');
  const [lastUpdated, setLastUpdated] = useState(null);

  const load = useCallback(async () => {
    if (!user?.id || !isConfigured) { setAccess('denied'); setLoading(false); return; }
    setLoading(true);
    const { data: role, error: roleError } = await supabase.from('user_roles').select('role').eq('user_id', user.id).eq('role', 'administrator').maybeSingle();
    if (roleError || !role) { setAccess('denied'); setLoading(false); return; }
    setAccess('allowed');

    const count = async (table, filters = []) => {
      let request = supabase.from(table).select('id', { count: 'exact', head: true });
      filters.forEach(([column, operator, value]) => { request = request[operator](column, value); });
      const result = await request;
      return result.error ? null : result.count;
    };
    const [users, rides, homes, cargo, payments, rideRows, ticketRows, safetyRows] = await Promise.all([
      count('profiles'),
      count('rides'),
      count('properties'),
      count('cargo_orders'),
      count('payments'),
      supabase.from('rides').select('id,status,pickup_label,destination_label,service_level,created_at,estimated_fare_ngn_kobo').order('created_at', { ascending: false }).limit(8),
      supabase.rpc('admin_list_support_tickets'),
      supabase.rpc('admin_list_safety_events'),
    ]);
    setMetrics({ users, rides, homes, cargo, payments });
    if (rideRows.error) showToast('Recent ride activity is temporarily unavailable.');
    setRecentRides(rideRows.data || []);
    if (ticketRows.error || safetyRows.error) showToast('Some operations queues could not be loaded.');
    setTickets(ticketRows.data || []);
    setSafety(safetyRows.data || []);
    setLastUpdated(new Date());
    setLoading(false);
  }, [user?.id, showToast]);

  useEffect(() => { load(); }, [load]);

  const openTickets = tickets.filter(item => !['resolved', 'closed'].includes(item.status));
  const openSafety = safety.filter(item => !['resolved', 'closed'].includes(item.status));
  const filteredRides = useMemo(() => {
    const term = query.trim().toLowerCase();
    if (!term) return recentRides;
    return recentRides.filter(ride => [ride.pickup_label, ride.destination_label, ride.status, ride.service_level, ride.id].some(value => String(value || '').toLowerCase().includes(term)));
  }, [query, recentRides]);

  if (access === 'checking' || (loading && access !== 'allowed')) return <div className="page subpage"><div className="admin-loading">Checking administrator access…</div></div>;
  if (access === 'denied') return <motion.div className="page subpage"><section className="admin-denied"><HugeiconsIcon icon={Shield01Icon} size={34}/><h1>Administrator access required</h1><p>This workspace is restricted to approved MoVara administrators.</p><button className="button primary" onClick={() => navigate('account')}>Return to account</button></section></motion.div>;

  const cards = [
    { label: 'Registered accounts', value: metrics.users, caption: 'Customer and partner profiles', icon: UserCircleIcon, tone: 'blue' },
    { label: 'Total rides', value: metrics.rides, caption: 'All recorded trip requests', icon: Car01Icon, tone: 'violet' },
    { label: 'Property listings', value: metrics.homes, caption: 'Marketplace inventory', icon: Home01Icon, tone: 'green' },
    { label: 'Cargo orders', value: metrics.cargo, caption: 'Delivery requests recorded', icon: Building03Icon, tone: 'amber' },
  ];

  return <motion.div className="page subpage admin-dashboard" initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: .28 }}>
    <div className="admin-topline"><div><span className="eyebrow">MOVARA CONTROL ROOM</span><h1>Good day, Admin.</h1><p>Your operations overview, all in one place.</p></div><div className="admin-top-actions"><span className="admin-live"><i/> Live workspace</span><button className="admin-refresh" onClick={load} disabled={loading}><span className={loading ? 'admin-spin' : ''}>↻</span> Refresh</button></div></div>
    <div className="admin-welcome"><div><span className="admin-welcome-kicker">OPERATIONS SNAPSHOT</span><h2>Keep every journey moving.</h2><p>Review platform activity, clear operational queues and manage the services that power MoVara.</p></div><div className="admin-welcome-mark"><img src={import.meta.env.BASE_URL + 'icon-192.png'} alt="MoVara"/></div></div>
    <div className="admin-stat-grid">{cards.map(card => <article className="admin-stat-card" key={card.label}><div className={'admin-stat-icon '+card.tone}><HugeiconsIcon icon={card.icon} size={21}/></div><span>{card.label}</span><strong>{card.value === null ? '—' : Number(card.value).toLocaleString('en-NG')}</strong><small>{card.caption}</small></article>)}</div>
    <div className="admin-queue-grid">
      <button className="admin-queue-card" onClick={() => navigate('admin-support')}><span className="admin-queue-icon warning"><HugeiconsIcon icon={Shield01Icon} size={20}/></span><span><b>{openSafety.length}</b><small>Safety cases to review</small></span><HugeiconsIcon icon={ArrowRight01Icon} size={19}/></button>
      <button className="admin-queue-card" onClick={() => navigate('admin-support')}><span className="admin-queue-icon blue"><HugeiconsIcon icon={UserCircleIcon} size={20}/></span><span><b>{openTickets.length}</b><small>Open support tickets</small></span><HugeiconsIcon icon={ArrowRight01Icon} size={19}/></button>
      <button className="admin-queue-card" onClick={() => navigate('admin-properties')}><span className="admin-queue-icon green"><HugeiconsIcon icon={Home01Icon} size={20}/></span><span><b>Review</b><small>Property moderation queue</small></span><HugeiconsIcon icon={ArrowRight01Icon} size={19}/></button>
    </div>
    <div className="admin-section-heading"><div><span className="eyebrow">PLATFORM MANAGEMENT</span><h2>Operations modules</h2><p>Jump directly into a service workspace.</p></div></div>
    <div className="admin-module-grid">{modules.map(item => <button className="admin-module-card" key={item.title} onClick={() => navigate(item.page)}><span className={'admin-module-icon '+item.tone}><HugeiconsIcon icon={item.icon} size={22}/></span><span className="admin-module-copy"><b>{item.title}</b><small>{item.detail}</small></span><HugeiconsIcon className="admin-module-arrow" icon={ArrowRight01Icon} size={19}/></button>)}</div>
    <section className="admin-recent-panel"><div className="admin-section-heading recent-heading"><div><span className="eyebrow">LATEST ACTIVITY</span><h2>Recent ride requests</h2><p>Latest trip records available to your admin account.</p></div><label className="admin-search"><HugeiconsIcon icon={Search01Icon} size={17}/><input value={query} onChange={event => setQuery(event.target.value)} placeholder="Search recent rides" aria-label="Search recent rides"/></label></div>
      <div className="admin-table-wrap"><table className="admin-table"><thead><tr><th>ROUTE</th><th>SERVICE</th><th>STATUS</th><th>REQUESTED</th><th>FARE</th></tr></thead><tbody>{filteredRides.map(ride => <tr key={ride.id}><td><b>{ride.pickup_label || 'Pickup pending'}</b><small>to {ride.destination_label || 'Destination pending'}</small></td><td>{String(ride.service_level || 'Ride').replaceAll('_',' ')}</td><td><span className={'admin-status status-'+String(ride.status || 'unknown').replaceAll('_','-')}>{String(ride.status || 'unknown').replaceAll('_',' ')}</span></td><td>{dateLabel(ride.created_at)}</td><td>{ride.estimated_fare_ngn_kobo ? money(ride.estimated_fare_ngn_kobo) : '—'}</td></tr>)}{!filteredRides.length && <tr><td colSpan="5" className="admin-empty">{loading ? 'Loading activity…' : 'No matching ride activity found.'}</td></tr>}</tbody></table></div>
    </section>
    <div className="admin-footer-note"><span><HugeiconsIcon icon={CheckmarkCircle02Icon} size={17}/> Administrator session verified</span><small>{lastUpdated ? 'Last refreshed ' + lastUpdated.toLocaleTimeString('en-NG', { hour: '2-digit', minute: '2-digit' }) : 'Waiting for data'}</small></div>
    <div className="admin-secondary-links"><button onClick={() => navigate('admin-finance')}>Payments overview</button><button onClick={() => navigate('admin-pricing')}>Fare configuration</button><button onClick={() => navigate('account')}>Account settings</button></div>
  </motion.div>;
}
