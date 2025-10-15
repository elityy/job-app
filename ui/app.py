import os
import requests
import streamlit as st

API_BASE = os.getenv("API_BASE", "http://localhost:8000")

st.set_page_config(page_title="JobApp", layout="wide")
st.title("JobApp — MVP")

st.sidebar.header("Search")
q = st.sidebar.text_input("Keywords", "")
loc = st.sidebar.text_input("Location", "")

if st.sidebar.button("Search"):
    r = requests.get(f"{API_BASE}/jobs", params={"q": q, "location": loc})
    if r.ok:
        st.session_state["results"] = r.json()
    else:
        st.error("API error")

results = st.session_state.get("results", [])
for job in results:
    with st.container(border=True):
        st.subheader(f"{job['title']} @ {job.get('company','')}")
        st.caption(job.get("location",""))
        cols = st.columns(2)
        if cols[0].button("Save", key=f"save-{job['id']}"):
            rr = requests.post(f"{API_BASE}/saved/{job['id']}/save")
            if rr.ok:
                st.success("Saved!")
        if cols[1].button("Generate Cover Letter", key=f"gen-{job['id']}"):
            rr = requests.post(f"{API_BASE}/generate/cover-letter", params={"saved_job_id": job["id"]})
            st.info(f"Task queued: {rr.json().get('task_id')}")
