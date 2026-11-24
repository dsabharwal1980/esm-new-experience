import type { RouteObject } from 'react-router';
import AppLayout from '@/appLayout';
import Workspace from './pages/Workspace';

export const routes: RouteObject[] = [
  {
    path: '/',
    element: <AppLayout />,
    children: [
      { index: true, element: <Workspace />, handle: { showInNavigation: false, label: 'Workspace' } },
      { path: '*', element: <Workspace /> },
    ],
  },
];
