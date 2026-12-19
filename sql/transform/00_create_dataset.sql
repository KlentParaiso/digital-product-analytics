-- Analytical dataset (US, same location as the public source). Sandbox applies 60-day table expiration.
CREATE SCHEMA IF NOT EXISTS `{{PROJECT_ID}}.ga4_analytics`
OPTIONS (location = 'US', description = 'Cleaned GA4 sample layers. Rebuild with sql/transform/00-04.');
