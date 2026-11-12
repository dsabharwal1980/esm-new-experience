// Schedules the daily coworker clean-up once (02:15): open cards expire after 24 hours, requests are removed after 30 days.
Integer n = [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name = 'ESM Coworker clean-up'];
if (n == 0) { System.schedule('ESM Coworker clean-up', '0 15 2 * * ?', new EsmCoworkerCleanup()); System.debug('SCHEDULE daily clean-up scheduled at 02:15'); }
else System.debug('SCHEDULE daily clean-up already scheduled');
