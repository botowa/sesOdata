class Z_CL_MM_SES_BASE_DPC_EXT definition
  public
  inheriting from Z_CL_MM_SES_BASE_DPC
  create public .

public section.

  methods /IWBEP/IF_MGW_APPL_SRV_RUNTIME~GET_STREAM
    redefinition .
protected section.

  types:
    T_PO_ITEMS TYPE TABLE OF bapiekpo .

  methods FILL_ENTRYSHEET_HEADER
    importing
      !IM_FLAG_ACCEPTANCE type ABAP_BOOL
      !IM_PCK_NO type PACKNO
      !IM_SERVICES type ZMM_SES_SERVICE_S
      !IM_FIN_ENTRY type ABAP_BOOL
    changing
      !LS_ENTRYSHEETHEADER type BAPIESSRC .
  methods STORE_ATTACHMENT
    importing
      !IV_DEEP_ENTITY type ZMM_SES_DEEP_ENTITY_S .
  methods CREATE_SES
    importing
      !IM_DEEP_ENTITY type ZMM_SES_DEEP_ENTITY_S
      !IM_POITEM type BAPIMEPOITEM_TP
      !IM_SERVICES type BAPIESLLC_TP
      !IM_ACCOUNT type BAPIMEPOACCOUNT_TP
      !IM_AUTO_RELEASE type ABAP_BOOL optional
    returning
      value(RV_SHEET_NUMBER) type LBLNI
    raising
      /IWBEP/CX_MGW_BUSI_EXCEPTION .
  methods GET_EKORG
    returning
      value(RV_EKORG) type EKORG .
  methods GET_EKGRP
    returning
      value(RV_EKGRP) type EKGRP .
  methods ADAPT_PO_POSITION
    importing
      !IT_ITEMS type T_PO_ITEMS
      !IV_ITEMNR type EBELP
    returning
      value(RV_ITEM_NR) type I .

  methods ATTACHMENTSET_GET_ENTITYSET
    redefinition .
  methods PURCHASEORDERSET_GET_ENTITYSET
    redefinition .
  methods SERVICEENTRYSHEE_GET_ENTITY
    redefinition .
  methods SERVICEENTRYSHEE_GET_ENTITYSET
    redefinition .
  methods SERVICESET_GET_ENTITYSET
    redefinition .
private section.
ENDCLASS.



CLASS Z_CL_MM_SES_BASE_DPC_EXT IMPLEMENTATION.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Public Method Z_CL_MM_SES_BASE_DPC_EXT->/IWBEP/IF_MGW_APPL_SRV_RUNTIME~GET_STREAM
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING(optional)
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING(optional)
* | [--->] IV_SOURCE_NAME                 TYPE        STRING(optional)
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH(optional)
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [<---] ER_STREAM                      TYPE REF TO DATA
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_ENTITY_CNTXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD /iwbep/if_mgw_appl_srv_runtime~get_stream.
    "Read the attachment to the given SES and return the file content as an XSTRING in ER_STREAM
    "Note that ER_STREAM needs to be of type TY_S_MEDIA_RESOURCE which consists of 2 fields:
    "- Mimetype of the attachment
    "- File content of the attachemtn as XSTRING
    "Internal SES number is passed as a parameter to the method in IT_KEY_TAB

    DATA: ls_media_resource TYPE ty_s_media_resource,
          lv_doc_id         TYPE ztome-arc_doc_id,
          lv_ztome_entry    TYPE ztome,
          lt_bin_data       TYPE STANDARD TABLE OF tbl1024 WITH DEFAULT KEY,
          lv_xstring        TYPE xstring,
          lv_mimetype       TYPE c LENGTH 32.

    " reading input dms doc number

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<doc_key>) WITH KEY name = 'DmsDocNumber'.

    CHECK <doc_key> IS ASSIGNED.

    lv_doc_id = <doc_key>-value.

    " selecting the ztome entry using the dms number

    SELECT SINGLE *
      FROM ztome
      INTO CORRESPONDING FIELDS OF @lv_ztome_entry
      WHERE arc_doc_id = @lv_doc_id.

    CHECK lv_ztome_entry IS NOT INITIAL.

    " Getting the mimetype
    " Note: all files seem to be stored as application/pdf in the Doxis - if we return another mimetype, the file cannot be opened on the end user PC
*    CASE lv_ztome_entry-ar_object.
*      WHEN 'ZSES_JPG'.
*        lv_mimetype = 'image/jpeg'.
*      WHEN 'ZSES_PNG'.
*        lv_mimetype = 'image/png'.
*      WHEN 'ZSES_PDF'.
*        lv_mimetype = 'application/pdf'.
*    ENDCASE.

    CALL FUNCTION 'SCMS_AO_STATUS'
      EXPORTING
        arc_id   = lv_ztome_entry-archiv_id
        doc_id   = lv_ztome_entry-arc_doc_id
      IMPORTING
        mimetype = lv_mimetype.

    " Getting the binary content

    DATA(lv_data_length) = 0.

    CALL FUNCTION 'SCMS_AO_TABLE_GET'
      EXPORTING
        arc_id = lv_ztome_entry-archiv_id
        doc_id = lv_ztome_entry-arc_doc_id
      IMPORTING
        length = lv_data_length
      TABLES
        data   = lt_bin_data.

    " converting binary to xstring

    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING
        input_length = CONV i( lv_data_length )
      IMPORTING
        buffer       = lv_xstring
      TABLES
        binary_tab   = lt_bin_data.

    " returning values

    ls_media_resource-mime_type = lv_mimetype.
    ls_media_resource-value = lv_xstring.

    me->copy_data_to_ref(
      EXPORTING
        is_data = ls_media_resource
      CHANGING
        cr_data = er_stream
    ).
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->ADAPT_PO_POSITION
* +-------------------------------------------------------------------------------------------------+
* | [--->] IT_ITEMS                       TYPE        T_PO_ITEMS
* | [--->] IV_ITEMNR                      TYPE        EBELP
* | [<-()] RV_ITEM_NR                     TYPE        I
* +--------------------------------------------------------------------------------------</SIGNATURE>
  method ADAPT_PO_POSITION.
  endmethod.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->ATTACHMENTSET_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_ATTACHMENT
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD attachmentset_get_entityset.
    "Read all attachments connected to the given service entry sheet and return them in ET_ENTITYSET
    "Note that we do not need the file content here, we only need to metadata of the file like filename, mimetype, etc.
    "The content will be returned in the GET_STREAM method
    "The number of the service entry sheet is provided in IT_KEY_TAB as a parameter to the method

    TYPES: BEGIN OF ls_att_info,
             po_number  TYPE ebeln,
             ses_number TYPE lblni,
             doc_number TYPE saeardoid,
             filename   TYPE toaat-filename,
             mimetype   TYPE ztome-reserve,
           END OF ls_att_info.

    DATA: lv_es_number     TYPE lblni,
          lv_po_number     TYPE ebeln,
          lv_es_header     TYPE bapiessr,
          lt_ztome_entries TYPE TABLE OF ztome,
          lt_attachments   TYPE z_cl_mm_ses_base_mpc=>tt_attachment,
          lv_attachment    TYPE z_cl_mm_ses_base_mpc=>ts_attachment.

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<es_key>) WITH KEY name = 'SheetNumber'.
    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<es_poNo>) WITH KEY name = 'PoNumber'.

    CHECK <es_key> IS ASSIGNED.

    lv_es_number = <es_key>-value.

    CHECK <es_pono> IS NOT INITIAL. "CHECK lv_es_header IS NOT INITIAL.    " SES-number does not exists

    "Using data from it_key_tab instead of BAPI_ENTRYSHEET_GETDETAIL -> Does not provide any data in the header
    UNPACK <es_pono>-value TO lv_po_number.
    "lv_po_number = <es_pono>-value. "lv_po_number = lv_es_header-po_number.




    " Getting all attached file entries from ztome table

    SELECT *
      FROM ztome
      INTO TABLE @lt_ztome_entries
      WHERE object_id LIKE @lv_po_number.

    " Looping through all entries and set data

    LOOP AT lt_ztome_entries INTO DATA(lv_ztome_entry).
      CLEAR lv_attachment.
      DATA: lt_ao_comp  TYPE TABLE OF scms_compsl,
            lv_filename TYPE toaat-filename.

      " Set po-number, ses-number, dms-doc-number

      lv_attachment-po_number = lv_po_number.
      lv_attachment-sheet_number = lv_es_number.
      lv_attachment-doc_number = lv_ztome_entry-arc_doc_id.

      " Get/Set Filename out of toaat-table

      SELECT SINGLE filename
        FROM toaat
        INTO lv_filename
        WHERE arc_doc_id = lv_ztome_entry-arc_doc_id.

      lv_attachment-title = lv_filename.

      " get mimetype using ARCHIVOBJECT_STATUS
      " Return correct mimetype since all files are converted to PDF in Doxis
      CASE lv_ztome_entry-ar_object.
        WHEN 'ZSES_JPG'.
          lv_attachment-mime_type = 'image/jpeg'.
        WHEN 'ZSES_PNG'.
          lv_attachment-mime_type = 'image/png'.
        WHEN 'ZSES_PDF'.
          lv_attachment-mime_type = 'application/pdf'.
      ENDCASE.

*      CALL FUNCTION 'ARCHIVOBJECT_STATUS'
*        EXPORTING
*          archiv_doc_id = lv_ztome_entry-arc_doc_id
*          archiv_id     = lv_ztome_entry-archiv_id
*        TABLES
*          compsl        = lt_ao_comp.
*      READ TABLE lt_ao_comp INTO DATA(lv_ao_comp) INDEX 1.
*      lv_attachment-mime_type = lv_ao_comp-mimetype.



      INSERT lv_attachment INTO TABLE lt_attachments.
    ENDLOOP.

    et_entityset = lt_attachments.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->CREATE_SES
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* | [--->] IM_POITEM                      TYPE        BAPIMEPOITEM_TP
* | [--->] IM_SERVICES                    TYPE        BAPIESLLC_TP
* | [--->] IM_ACCOUNT                     TYPE        BAPIMEPOACCOUNT_TP
* | [--->] IM_AUTO_RELEASE                TYPE        ABAP_BOOL(optional)
* | [<-()] RV_SHEET_NUMBER                TYPE        LBLNI
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD create_ses.

    DATA: ls_entrysheetservice           TYPE bapiesllc,
          ls_entrysheetservice1          TYPE bapiesllc,
          lt_entrysheetservice           LIKE TABLE OF ls_entrysheetservice,
          lt_return                      TYPE TABLE OF bapiret2,
          lt_entrysheetaccountassignment TYPE TABLE OF bapiesknc,
          ls_entrysheetaccountassignment TYPE bapiesknc,
          lt_entrysheetheadertext        TYPE TABLE OF bapiessrtx,
          lt_entrysheetservicestexts     TYPE TABLE OF bapieslltx,
          lt_entrysheetsrvaccassvalues   TYPE TABLE OF bapiesklc,
          ls_entrysheetheader            TYPE bapiessrc,
          lv_testrun                     TYPE bapi2091-testrun,
          lv_entrysheet                  TYPE bapiessr-sheet_no,
          lv_line_number                 TYPE bapiesllc-line_no.
    DATA(lt_toservices) = im_deep_entity-toservices.

    SORT lt_toservices BY po_position.

    DELETE lt_toservices WHERE amount = 0.

    LOOP AT lt_toservices INTO DATA(ls_services)
      GROUP BY ( po_position = ls_services-po_position )
      ASSIGNING FIELD-SYMBOL(<group>).

      REFRESH lt_entrysheetservice.
      REFRESH lt_entrysheetaccountassignment.

      lv_line_number = 1.

      LOOP AT GROUP <group> ASSIGNING FIELD-SYMBOL(<ls_services>).
        TRY.
            DATA(pck_no) = im_poitem[ po_item  = <ls_services>-po_position ]-pckg_no.
            DATA(sub_no) = im_services[ pckg_no = pck_no ]-subpckg_no.

            "Only the first time
            IF  ls_entrysheetservice IS INITIAL.

              DATA(ls_service2) = im_services[ pckg_no = pck_no ].
              MOVE-CORRESPONDING ls_service2 TO ls_entrysheetservice.
              fill_entrysheet_header(
                EXPORTING
                  im_flag_acceptance  = im_auto_release
                  im_pck_no           = pck_no
                  im_services         = <ls_services>
                  im_fin_entry        = ''
                CHANGING
                  ls_entrysheetheader = ls_entrysheetheader
              ).
              ls_entrysheetheader-ext_number = im_deep_entity-vendor_sheet_number.
              APPEND ls_entrysheetservice TO lt_entrysheetservice.

            ENDIF.


            CLEAR: ls_entrysheetservice.
            READ TABLE im_services INTO DATA(ls_service1)
            WITH KEY pckg_no = sub_no
            service = <ls_services>-service_number .

            IF sy-subrc = 0.
              "base service
              IF ls_service1-quantity LT <ls_services>-amount.
                CLEAR ls_entrysheetheader-acceptance.
              ENDIF.

              MOVE-CORRESPONDING ls_service1 TO ls_entrysheetservice.
            ELSE.
              "unplanned / additional service
              ls_entrysheetservice-service = <ls_services>-service_number.
              ls_entrysheetservice-pckg_no = ls_service1-pckg_no.
            ENDIF.
            ls_entrysheetservice-quantity = <ls_services>-amount.
            ls_entrysheetservice-base_uom  = <ls_services>-unit.
            ls_entrysheetservice-short_text  = <ls_services>-service_text.
*            ls_entrysheetservice-line_no = <ls_services>-service_position.
            ls_entrysheetservice-line_no = lv_line_number.
            ADD 1 TO lv_line_number.

            APPEND ls_entrysheetservice TO lt_entrysheetservice.


            DATA(ls_account) = im_account[ po_item = <ls_services>-po_position ].
            MOVE-CORRESPONDING ls_account TO ls_entrysheetaccountassignment.
            APPEND ls_entrysheetaccountassignment TO lt_entrysheetaccountassignment.
          CATCH cx_sy_itab_line_not_found.
        ENDTRY.
      ENDLOOP.

      CALL FUNCTION 'BAPI_ENTRYSHEET_CREATE'
        EXPORTING
          entrysheetheader            = ls_entrysheetheader
          testrun                     = lv_testrun
          no_commit = 'X'
        IMPORTING
          entrysheet                  = lv_entrysheet
        TABLES
          entrysheetaccountassignment = lt_entrysheetaccountassignment
          entrysheetservices          = lt_entrysheetservice
          entrysheetsrvaccassvalues   = lt_entrysheetsrvaccassvalues
          return                      = lt_return
          entrysheetservicestexts     = lt_entrysheetservicestexts
          entrysheetheadertext        = lt_entrysheetheadertext.

      IF line_exists( lt_return[ type = 'E' ] ).

        DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).


        lr_msg_cont->add_messages_from_bapi(
          EXPORTING
            it_bapi_messages          = lt_return    " Return parameter table
        ).
        RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
          EXPORTING
            message_container = lr_msg_cont.
      ENDIF.

      rv_sheet_number = lv_entrysheet.

      CLEAR:  ls_entrysheetheader,
              ls_entrysheetservice.
      REFRESH lt_entrysheetservice.
    ENDLOOP.

    COMMIT WORK AND WAIT.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->FILL_ENTRYSHEET_HEADER
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_FLAG_ACCEPTANCE             TYPE        ABAP_BOOL
* | [--->] IM_PCK_NO                      TYPE        PACKNO
* | [--->] IM_SERVICES                    TYPE        ZMM_SES_SERVICE_S
* | [--->] IM_FIN_ENTRY                   TYPE        ABAP_BOOL
* | [<-->] LS_ENTRYSHEETHEADER            TYPE        BAPIESSRC
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD fill_entrysheet_header.
    ls_entrysheetheader-acceptance = im_flag_acceptance.
    ls_entrysheetheader-pckg_no =  im_pck_no.
    ls_entrysheetheader-doc_date = sy-datum.
    ls_entrysheetheader-fin_entry = im_fin_entry.
    ls_entrysheetheader-post_date = sy-datum.
    ls_entrysheetheader-begdate = sy-datum.
    ls_entrysheetheader-enddate  = sy-datum.
    ls_entrysheetheader-po_number = im_services-po_number.
    ls_entrysheetheader-short_text = im_services-service_text.
    ls_entrysheetheader-po_item = im_services-po_position.
    ls_entrysheetheader-ext_number = im_services-vendor_service_number.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->GET_EKGRP
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKGRP                       TYPE        EKGRP
* +--------------------------------------------------------------------------------------</SIGNATURE>
  method GET_EKGRP.
  endmethod.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->GET_EKORG
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKORG                       TYPE        EKORG
* +--------------------------------------------------------------------------------------</SIGNATURE>
  method GET_EKORG.
  endmethod.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->PURCHASEORDERSET_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_PURCHASEORDER
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderset_get_entityset.
    "Get all purchase orders (PO) that match the given filter criteria in IT_FILTER_SELECT_OPTIONS
    "Possible filters are:
    "- Completed flag AND creation date
    "- Vendor number OR vendor name OR purchase order number OR creation date
    "A PO is considered as completed as soon as all positions have the final delivery mark

    "Also make sure that vendors only see purchase orders that are assigned to them
    "Therefore, check the user parameter LIF using BAPI_USER_GET_DETAIL
    "If the parameter is set, it contains the vendor number - only return purchase orders for that vendor (that match the filter criteria)
    "If the parameter is not set, we are an internal employee and therefore we do not need to restrict the result set by vendor number

    "For each purchase order return the PO number, the creation date and the vendor name and number
    "Other fields are not required and will only be returned in the GET_ENTITY method

    "Dummy code without considering filters
*    select ekko~ebeln as po_number,
*           ekko~lifnr as vendor_number,
*           ekko~llief as vendor_name,
*           ekko~aedat as creation_date,
*           ekko~ernam as purchaser_name,
*           lfa1~name1 as contact_person_name,
*           lfa1~telf1 as contact_person_phone
*      from ekko
*      inner join lfa1 on ekko~lifnr = lfa1~lifnr
*      into corresponding fields of table @et_entityset
*      up to 100 rows.
    DATA: lr_ponumber      TYPE RANGE OF char20,
          lr_vendornumber  TYPE RANGE OF char20,
          lr_vendorname    TYPE RANGE OF char50,
          lr_creationdate  TYPE RANGE OF char12, "To be checked
          lv_completed     TYPE abap_bool,
          lv_completed_val TYPE abap_bool,
          lv_lifnr         TYPE w_lifnr,
          lr_lifnr         TYPE RANGE OF w_lifnr,
          lr_ekorg         TYPE RANGE OF ekorg,
          lr_ekgrp         TYPE RANGE OF ekgrp.
    GET PARAMETER ID 'LIF' FIELD lv_lifnr.
    IF lv_lifnr IS NOT INITIAL.
      CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
        EXPORTING
          input  = lv_lifnr
        IMPORTING
          output = lv_lifnr.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_lifnr ) TO lr_lifnr.
    ENDIF.

    "Tobias Schießl, Get EKORG and EKGRP from customizing and restrict resulting entities
    DATA(lv_ekorg) = me->get_ekorg( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekorg ) TO lr_ekorg.
    DATA(lv_ekgrp) = me->get_ekgrp( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekgrp ) TO lr_ekgrp.

    DATA ls_filter LIKE LINE OF it_filter_select_options.

    "Get all specified filters
    TRY .
        ls_filter = it_filter_select_options[ property = 'PoNumber' ].
        lr_ponumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'VendorNumber' ].
        lr_vendornumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'VendorName' ].
        lr_vendorname = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.

    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'CreationDateText' ].

        "Tobias Schießl, parse date: expected format is *dd.mm.yyyy*(including the stars)
        LOOP AT ls_filter-select_options ASSIGNING FIELD-SYMBOL(<ls_date_text>).
          APPEND INITIAL LINE TO lr_creationdate ASSIGNING FIELD-SYMBOL(<ls_date_range>).
          <ls_date_range>-sign = <ls_date_text>-sign.
          <ls_date_range>-option = <ls_date_text>-option.

          IF strlen( <ls_date_text>-low ) GT 12.
            "Cannot be a date in format *dd.mm.yyyy*
            <ls_date_range>-low = <ls_date_text>-low.
            CONTINUE.
          ENDIF.

          TRY.
            DATA(lv_year) = <ls_date_text>-low+7.
            IF strlen( lv_year ) GT 4.
              "Remove * at the end of the year
              lv_year = lv_year+0(4).
            ENDIF.
          CATCH cx_root.
            lv_year = '*'.
          ENDTRY.

          IF lv_year IS INITIAL.
            lv_year = '*'.
          ENDIF.

          TRY.
            DATA(lv_month) = <ls_date_text>-low+4(2).
          CATCH cx_root.
            TRY.
              lv_month = <ls_date_text>-low+4(1) && '*'.
            CATCH cx_root.
            ENDTRY.
          ENDTRY.

          TRY.
            DATA(lv_day) = <ls_date_text>-low+1(2).
          CATCH cx_root.
            TRY.
              lv_day = <ls_date_text>-low+1(1) && '*'.
            CATCH cx_root.
            ENDTRY.
          ENDTRY.

          <ls_date_range>-low = lv_year && lv_month && lv_day.

          CLEAR: lv_year, lv_month, lv_day.
        ENDLOOP.
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.





*PO number, vendor number, vendor name - overrides the creation date
*and the completed status filte so these filters should not be
*applied if any of these filters is set
    IF lr_ponumber IS NOT INITIAL
      OR lr_vendorname IS NOT INITIAL
      OR lr_vendornumber IS NOT INITIAL.

      "TODO: Make sure that we only return purchase orders that are not completed
      SELECT ekko~ebeln AS po_number,
         ekko~lifnr AS vendor_number,
         ekko~aedat AS creation_date,
         lfa1~name1 AS vendor_name
         FROM ekko
         INNER JOIN lfa1 ON ekko~lifnr = lfa1~lifnr
         INNER JOIN ekpo ON ekko~ebeln = ekpo~ebeln
         INTO CORRESPONDING FIELDS OF TABLE @et_entityset
         WHERE  ( ekko~lifnr IN @lr_lifnr
                  AND ekpo~elikz = @abap_false
                  AND ekko~ekorg IN @lr_ekorg
                  AND ekko~ekgrp IN @lr_ekgrp ) AND
                ( ekko~ebeln IN @lr_ponumber
                  OR ekko~lifnr IN @lr_vendornumber
                  OR lfa1~name1 IN @lr_vendorname
                  OR ekko~aedat IN @lr_creationdate ).

      SORT et_entityset BY po_number.
      DELETE ADJACENT DUPLICATES FROM et_entityset COMPARING po_number.

    ELSE.
      CLEAR:ls_filter.
      TRY .
          ls_filter = it_filter_select_options[ property = 'CreationDate' ].
          lr_creationdate = VALUE #( FOR ls_options IN  ls_filter-select_options
                              ( sign = ls_options-sign
                                option = ls_options-option
                                low = ls_options-low  )
                                ).
        CATCH cx_sy_itab_line_not_found.
      ENDTRY.
      CLEAR:ls_filter.
      TRY .
          ls_filter = it_filter_select_options[ property = 'Completed' ].
          DATA(ls_completed) = ls_filter-select_options[ 1 ].
          lv_completed = ls_completed-low.
          lv_completed_val = abap_true.
        CATCH cx_sy_itab_line_not_found.
      ENDTRY.

      "TESTING BEGIN Tobias Schießl - Restrict POs to last 60 days
*      APPEND INITIAL LINE TO lr_creationdate ASSIGNING FIELD-SYMBOL(<ls_creation_date_filter>).
*      <ls_creation_date_filter>-sign = 'I'.
*      <ls_creation_date_filter>-option = 'GE'.
*      DATA(lv_low_date) = CONV dats( sy-datum - 60 ).
*      <ls_creation_date_filter>-low = lv_low_date.
      "TESTING END Tobias Schießl - Restrict POs to last 60 days

      SELECT ekko~ebeln AS po_number,
         ekko~lifnr AS vendor_number,
         ekko~aedat AS creation_date,
         lfa1~name1 AS vendor_name
         FROM ekko
         INNER JOIN lfa1 ON ekko~lifnr = lfa1~lifnr
         INTO CORRESPONDING FIELDS OF TABLE @et_entityset
*         UP TO 100 ROWS
         WHERE
        ekko~lifnr IN @lr_lifnr AND
        ekko~aedat IN @lr_creationdate AND
        ekko~ekorg IN @lr_ekorg AND
        ekko~ekgrp IN @lr_ekgrp.

    ENDIF.


    IF lv_completed_val EQ abap_true AND et_entityset IS NOT INITIAL .


      lr_ponumber =
        VALUE #( FOR ls_entityset IN et_entityset
               ( sign   = 'I'
                 option = 'EQ'
                 low    = ls_entityset-po_number  ) ).

      SELECT ebeln
      FROM ekpo
      WHERE ebeln IN @lr_ponumber
           AND elikz = @abap_false
      INTO TABLE @DATA(lt_ekpo).

*      SELECT eket~ebeln,
*             eket~ebelp,
*             eket~menge ,
*             eket~wemng,
*        ( ( eket~menge - eket~wemng )  ) AS quantity
*        FROM eket
*        WHERE ebeln IN @lr_ponumber
*        INTO TABLE @DATA(lt_eket).
*
      DATA(lr_ebeln) =
       VALUE range_ebeln_in_t( FOR ls_ekpo IN lt_ekpo
                             ( sign   = 'I'
                               option = 'EQ'
                               low    = ls_ekpo-ebeln  ) ).

      IF  lv_completed = abap_true.
*        LOOP AT  lt_eket ASSIGNING FIELD-SYMBOL(<fs_ekket>) WHERE quantity  > 0 .
*          DELETE et_entityset WHERE po_number EQ <fs_ekket>-ebeln.
*        ENDLOOP.
        DELETE et_entityset WHERE po_number IN  lr_ebeln.
      ELSE.
*
*        DELETE lt_eket WHERE quantity NE '0.00'.
*
*        DATA(lr_ebeln) =
*         VALUE range_ebeln_in_t( FOR ls_eket IN lt_eket
*                               ( sign   = 'I'
*                                 option = 'EQ'
*                                 low    = ls_eket-ebeln  ) ).
*
        DELETE et_entityset WHERE po_number NOT IN lr_ebeln.







      ENDIF.
    ENDIF.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->SERVICEENTRYSHEE_GET_ENTITY
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IO_REQUEST_OBJECT              TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [<---] ER_ENTITY                      TYPE        Z_CL_MM_SES_BASE_MPC=>TS_SERVICEENTRYSHEET
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_ENTITY_CNTXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD serviceentryshee_get_entity.
    "Get the details for the given entry sheet number in IT_KEY_TAB - this includes:
    "- Internal SES number
    "- Sheet number entered by the vendor (external SES number)
    "- Purchase order number
    "- Release status of the SES (in approval or released)
    "- Service date for the SES

    DATA: lv_po_number  TYPE ebeln,
          lv_es_number  TYPE lblni,
          lv_essr_value TYPE essr.

    " Reading input parameter

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<po_key>) WITH KEY name = 'PoNumber'.

    CHECK <po_key> IS ASSIGNED.

    lv_po_number = <po_key>-value.    " Example 4500916578

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<es_key>) WITH KEY name = 'SheetNumber'.

    CHECK <es_key> IS ASSIGNED.

    lv_es_number = <es_key>-value.     " Example 0001458289

    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING
        input  = lv_es_number
      IMPORTING
        output = lv_es_number.

    SELECT SINGLE *
      FROM essr
      INTO lv_essr_value
      WHERE ebeln = lv_po_number AND lblni = lv_es_number.

    CHECK lv_essr_value IS NOT INITIAL.

    " Set export parameter

    er_entity-po_number = lv_essr_value-ebeln.
    IF lv_essr_value-lzvon <> '00000000'.
      er_entity-service_date = lv_essr_value-lzvon.
    ENDIF.
    er_entity-sheet_number = lv_essr_value-lblni.
    er_entity-vendor_sheet_number = lv_essr_value-lblne.

    IF lv_essr_value-kzabn EQ abap_true.
      er_entity-status = text-000.
    ELSE.
      er_entity-status = text-001.
    ENDIF.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->SERVICEENTRYSHEE_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_SERVICEENTRYSHEET
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD serviceentryshee_get_entityset.
    "Get already submitted service entry sheets for the given purchase order (PO number is provided in IT_KEY_TAB)
    "Find all SES that refer to the given PO number and return them
    "For each SES found, return the following information:
    "- Internal SES number
    "- Sheet number entered by the vendor (external SES number)
    "- Purchase order number
    "- Release status of the SES (in approval or released)
    "- Service date for the SES

    DATA: lv_entrysheet  TYPE z_cl_mm_ses_base_mpc=>ts_serviceentrysheet,
          lt_entrysheets TYPE z_cl_mm_ses_base_mpc=>tt_serviceentrysheet,
          lv_po_number   TYPE ebeln.

    DATA: lt_essr_entries TYPE TABLE OF essr,
          lv_essr_entry   TYPE essr.

    " Reading input parameter

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<ls_key>) WITH KEY name = 'PoNumber'.

    CHECK <ls_key> IS ASSIGNED.

    lv_po_number = <ls_key>-value.    " Example: 4500916578

    SELECT *
      FROM essr
      INTO TABLE lt_essr_entries
      WHERE ebeln = lv_po_number
        AND loekz = abap_false.

    CHECK lt_essr_entries IS NOT INITIAL.

    " Looping through every entrysheet returned by the statement

    LOOP AT lt_essr_entries INTO lv_essr_entry.
      CLEAR lv_entrysheet.
      lv_entrysheet-po_number = lv_po_number.
      IF lv_essr_entry-lzvon <> '00000000'.
        lv_entrysheet-service_date = lv_essr_entry-lzvon.
      ENDIF.
      lv_entrysheet-sheet_number = lv_essr_entry-lblni.
      lv_entrysheet-vendor_sheet_number = lv_essr_entry-lblne.
      IF lv_essr_entry-kzabn EQ abap_true.
        lv_entrysheet-status = TEXT-000.
      ELSE.
        lv_entrysheet-status = TEXT-001.
      ENDIF.
      INSERT lv_entrysheet INTO TABLE lt_entrysheets.
    ENDLOOP.

    " Setting the export parameters

    SORT lt_entrysheets BY SERVICE_DATE DESCENDING.

    et_entityset = lt_entrysheets.



  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->SERVICESET_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_SERVICE
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD serviceset_get_entityset.
    "Get all services that were entered for the given SES (the internal SES number is provided as a key in IT_KEY_TAB)
    "For each service found, return the following information:
    "- PO number that the SES refers to
    "- PO position that the SES refers to
    "- Internal SES number
    "- Service position number within the SES
    "- Service number for the service within the SES
    "- Service text for the service within the SES
    "- Amount and unit that were entered for the service
    "- Vendors external service number (if available)
    "- A flag indicating if the service is a base service (check if the service is maintained in the service list for the PO position therefore)

    "DUMMY FROM TOBIAS SCHIEßL FOR DEEP INSERT
*    APPEND INITIAL LINE TO et_entityset ASSIGNING FIELD-SYMBOL(<ls_entity>).
*    APPEND INITIAL LINE TO et_entityset ASSIGNING <ls_entity>.

    DATA: lv_ses_number   TYPE lblni,
          lt_ses          TYPE z_cl_mm_ses_base_mpc=>tt_service,
          lv_ses          TYPE z_cl_mm_ses_base_mpc=>ts_service,
          lv_ses_header   TYPE bapiessr,
          lt_ses_services TYPE TABLE OF bapiesll,
          lv_ses_service  TYPE bapiesll,
          lt_po_services  TYPE TABLE OF bapiesllc,
          lt_po_items     TYPE TABLE OF bapiekpo.

    " Reading input parameter

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<ls_key>) WITH KEY name = 'SheetNumber'.

    CHECK <ls_key> IS ASSIGNED.

    lv_ses_number = <ls_key>-value.

    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING
        input  = lv_ses_number
      IMPORTING
        output = lv_ses_number.

    CALL FUNCTION 'BAPI_ENTRYSHEET_GETDETAIL'
      EXPORTING
        entrysheet          = lv_ses_number
      IMPORTING
        entrysheet_header   = lv_ses_header
      TABLES
        entrysheet_services = lt_ses_services.

    CALL FUNCTION 'BAPI_PO_GETDETAIL'
      EXPORTING
        purchaseorder              = lv_ses_header-po_number
      TABLES
        po_items                   = lt_po_items
      .

    CALL FUNCTION 'BAPI_PO_GETDETAIL1'
      EXPORTING
        purchaseorder = lv_ses_header-po_number
        services      = 'X'
      TABLES
        poservices    = lt_po_services.

    LOOP AT lt_ses_services INTO lv_ses_service.
      IF lv_ses_service-ext_line EQ 0000000000.   " Skips the first line returned by bapi wich is empty
        CONTINUE.
      ENDIF.

      CLEAR lv_ses.
      lv_ses-sheet_number = lv_ses_number.
      lv_ses-po_number = lv_ses_header-po_number.

      adapt_po_position(
        EXPORTING
          it_items   = lt_po_items
          iv_itemnr    = lv_ses_header-po_item
        RECEIVING
          rv_item_nr = DATA(lv_po_itemnr)
      ).

      lv_ses-po_position = lv_po_itemnr.

      lv_ses-amount = lv_ses_service-quantity.
      lv_ses-unit = lv_ses_service-base_uom.
      lv_ses-service_position = lv_ses_service-ext_line.
      lv_ses-service_number = lv_ses_service-service.
      lv_ses-service_text = lv_ses_service-short_text.
      lv_ses-vendor_service_number = lv_ses_service-ext_serv.

      IF lv_ses_service-service IS NOT INITIAL.
        DATA: lv_po_service TYPE bapiesllc.
        LOOP AT lt_po_services INTO lv_po_service WHERE ext_line = lv_ses_header-po_item.
         IF lv_ses_service-service EQ lv_po_service-service.
           lv_ses-is_base_service = abap_true.
           EXIT.
         ENDIF.
        ENDLOOP.
      ENDIF.

      INSERT lv_ses INTO TABLE lt_ses.
    ENDLOOP.

    et_entityset = lt_ses.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_BASE_DPC_EXT->STORE_ATTACHMENT
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD store_attachment.

    CONSTANTS: lc_repo       TYPE ztome-archiv_id VALUE 'Z1',
               lc_sap_object TYPE toaom-sap_object VALUE 'BUS2012'.

    DATA: lv_arc_doc_id TYPE toaat-arc_doc_id,
          lv_doc_type   TYPE toaom-ar_object,
          lv_creator    TYPE syuname,
          lt_path_split TYPE TABLE OF saepfad,
          lv_obj_id     TYPE sapb-sapobjid.

    lv_creator = sy-uname.

    LOOP AT iv_deep_entity-toattachments INTO DATA(lv_attachment).

      DATA: lt_mimetype_split  TYPE TABLE OF /saptrx/mimetype,
            lv_outdoc          TYPE toadt,
            lv_content_xstring TYPE xstring.

      SPLIT lv_attachment-mime_type AT '/' INTO TABLE lt_mimetype_split.
      DESCRIBE TABLE lt_mimetype_split LINES DATA(lv_mimetype_lines).
      READ TABLE lt_mimetype_split INTO DATA(lv_filetype) INDEX lv_mimetype_lines.

      TRANSLATE lv_filetype TO UPPER CASE.

      IF lv_filetype EQ 'PDF' OR lv_filetype EQ 'JPG' OR lv_filetype EQ 'PNG'.
        lv_doc_type = 'ZSES_' && lv_filetype.
      ELSEIF lv_filetype EQ 'JPEG'.
        lv_doc_type = 'ZSES_' && 'JPG'.
      ELSE.
        EXIT. " Filetype is not supported
      ENDIF.

      SPLIT lv_attachment-content AT ',' INTO DATA(lv_start) lv_attachment-content.

      CALL FUNCTION 'SCMS_BASE64_DECODE_STR'
        EXPORTING
          input  = lv_attachment-content
        IMPORTING
          output = lv_content_xstring.

      lv_obj_id = iv_deep_entity-po_number.

      CALL FUNCTION 'ARCHIV_CREATE_TABLE'
        EXPORTING
          ar_object  = lv_doc_type
          object_id  = lv_obj_id
          sap_object = lc_sap_object
          document   = lv_content_xstring
          filename   = lv_attachment-title
        IMPORTING
          outdoc     = lv_outdoc.
    ENDLOOP.

  ENDMETHOD.
ENDCLASS.