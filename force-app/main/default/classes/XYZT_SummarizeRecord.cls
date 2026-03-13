public class XYZT_SummarizeRecord {
    public class Request {
        @InvocableVariable(label='Record Id' required=true)
        public String recordId;
    }
    public class Response {
        @InvocableVariable(label='Record Summary')
        public String recordSummary;
    }
    @InvocableMethod(label='Summarize Record' description='Retrieves all fields for a record to be summarized by the agent.')
    public static List<Response> execute(List<Request> requests) {
        XYZT_GetRecordDetails.Request detailReq = new XYZT_GetRecordDetails.Request();
        detailReq.recordId = requests[0].recordId;
        List<XYZT_GetRecordDetails.Response> detailResp = XYZT_GetRecordDetails.execute(
            new List<XYZT_GetRecordDetails.Request>{detailReq}
        );
        Response resp = new Response();
        resp.recordSummary = detailResp[0].snapshot;
        return new List<Response>{resp};
    }
}
