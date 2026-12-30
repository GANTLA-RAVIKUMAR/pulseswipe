"""python -m unittest automation/test_jobs.py"""

import sys
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import jobs

TEXT = """Total Vacancies | 35,600 | Age 18 - 33 years. Fee | Rs 500 (General) | Rs 250 (others)
Opening date | 5th January 2027 | Last date | 03-02-2027 23:59 | Official Website | https://pstcl.org/"""
LINKS = [("https://pstcl.org/", "site"), ("https://unknown.example/apply", "Apply"), ("https://www.rrbapply.gov.in/#/auth/landing", "Click Here")]
GOOD = {"is_open_recruitment": True, "headline": "Railway hiring 35600", "role": "Pointsman", "organisation": "Railways", "vacancies": 35600, "eligibility": "10th pass; age 18 to 33".replace("10th", "Matric"), "start_date": "2027-01-05", "last_date": "2027-02-03", "fee": "General 500", "online": True, "apply_url": "https://www.rrbapply.gov.in/#/auth/landing"}


class CheckedJob(unittest.TestCase):
    def check(self, **changes):
        return jobs.checked_job({**GOOD, **changes}, TEXT, LINKS, today=date(2026, 12, 30))

    def test_confirmed_facts_are_kept(self):
        job, problem = self.check()
        self.assertIsNone(problem)
        self.assertEqual((job["vacancies"], job["start_date"], job["last_date"], job["fee"]), (35600, "2027-01-05", "2027-02-03", "General 500"))

    def test_invented_facts_are_dropped(self):
        job, _ = self.check(vacancies=999, fee="General 700", start_date="2027-01-09")
        self.assertEqual((job["vacancies"], job["fee"], job["start_date"]), (None, None, None))
        self.assertIsNone(self.check(fee="No fee")[0]["fee"])

    def test_unconfirmed_last_date_or_age_rejects(self):
        self.assertIsNone(self.check(last_date="2027-02-13")[0])
        self.assertIsNone(self.check(last_date=None)[0])
        self.assertIsNone(self.check(eligibility="Matric; age 18 to 40")[0])

    def test_closing_job_rejected(self):
        self.assertIsNone(jobs.checked_job(GOOD, TEXT, LINKS, today=date(2027, 2, 2))[0])
        self.assertIsNotNone(jobs.checked_job(GOOD, TEXT, LINKS, today=date(2027, 2, 1))[0])

    def test_empty_answers_become_unknown(self):
        job, _ = self.check(eligibility="As per the detailed trade-wise notification.", fee="No application fee mentioned")
        self.assertEqual((job["eligibility"], job["fee"]), (None, None))
        self.assertNotIn("Eligibility", jobs.job_summary(job))

    def test_headline_has_no_hiring_verb(self):
        self.assertEqual(jobs.plain_headline("Railway Board hiring 35600 Group D posts"), "Railway Board: 35600 Group D posts")
        self.assertEqual(jobs.plain_headline("PSTCL Hiring for 637 posts"), "PSTCL: 637 posts")
        self.assertEqual(jobs.plain_headline("JIPMER Recruitment 2026 for 90 Posts"), "JIPMER: 90 Posts")

    def test_only_official_links(self):
        self.assertEqual(self.check(apply_url="https://unknown.example/apply")[0]["apply_url"], "https://pstcl.org/")
        self.assertEqual(self.check(apply_url="https://evil.example/")[0]["apply_url"], "https://pstcl.org/")
        for link in ("https://t.me/x", "https://t.ly/MSPs", "https://forms.gle/a", "https://docs.google.com/forms/x", "https://www.freejobalert.com/a", "https://wa.me/1"):
            self.assertTrue(jobs._NOT_OFFICIAL.search(link.split("/")[2]), link)
        for link in ("pstcl.org", "ibpsreg.ibps.in", "www.rrbapply.gov.in", "hal-india.co.in", "nainitalbank.bank.in"):
            self.assertFalse(jobs._NOT_OFFICIAL.search(link), link)


if __name__ == "__main__":
    unittest.main()
