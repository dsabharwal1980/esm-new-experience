import { Outlet } from 'react-router';
import UpdateBar from '@/components/UpdateBar';

export default function AppLayout() {
  return <><UpdateBar /><Outlet /></>;
}
